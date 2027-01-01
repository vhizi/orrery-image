#!/usr/bin/env bash
# Checks what Orrery's boot-health script decides, using stand-ins for the system's commands. Takes a few seconds and
# changes nothing on this machine. Needs jq. The real thing is tested by tests/boot-health.sh.
set -uo pipefail
cd "$(dirname "$0")/.."
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$W/bin" "$W/boot" "$W/store"
sed -e "s#/boot/grub2#$W/boot#g; s#/var/lib/orrery/boot-health#$W/store#; s#/run/orrery-failed-check#$W/failed#; s#/run/orrery-start-counted#$W/counted#g; s#/run/systemd/ask-password#$W/ask#g; s#/boot/orrery-stuck#$W/orrery-stuck#g; s#/run/systemd/sessions#$W/sessions#g; s#/run/orrery-start-failed#$W/start-failed#g; s#/run/orrery-checks-failed#$W/checks-failed#g; s#/run/orrery-restart-choice#$W/choice#g; s#\[\[ -w /boot \]\]#true#" \
  system_files/usr/libexec/orrery/boot-health > "$W/bh"
cat > "$W/bin/grub2-editenv" <<'E'
#!/usr/bin/env bash
f=$1; touch "$f"
case $2 in
  list) cat "$f" ;;
  set) shift 2; for kv; do sed -i "/^${kv%%=*}=/d" "$f"; echo "$kv" >> "$f"; done ;;
  unset) sed -i "/^$3=/d" "$f" ;;
esac
E
printf '#!/usr/bin/env bash\nif [[ $1 == rollback ]]; then echo WENT-BACK; [[ ! -e %s/cant-go-back ]]; exit; fi\n[[ -s %s/status ]] && cat %s/status\n' "$W" "$W" "$W" > "$W/bin/bootc"
printf '#!/usr/bin/env bash\n[[ -s %s/offered ]] && cat %s/offered\n' "$W" "$W" > "$W/bin/skopeo"
printf '#!/usr/bin/env bash\nif [[ $1 == show ]]; then cat %s/health; else echo "RESTART"; fi\n' "$W" > "$W/bin/systemctl"
printf '#!/usr/bin/env bash\ncat %s/fs 2>/dev/null || echo ext2/ext3\n' "$W" > "$W/bin/stat"
printf '#!/usr/bin/env bash\necho /dev/vda3\n' > "$W/bin/findmnt"
printf '#!/usr/bin/env bash\ncat %s/types 2>/dev/null || printf "part\\ndisk\\n"\n' "$W" > "$W/bin/lsblk"
printf '#!/usr/bin/env bash\n[[ ! -e %s/no-screen ]] && echo "SCREEN $*"\n' "$W" > "$W/bin/plymouth"
printf '#!/usr/bin/env bash\nexit 0\n' | tee "$W/bin/sleep" "$W/bin/journalctl" > /dev/null
cat > "$W/bin/setpriv" <<X
#!/usr/bin/env bash
case "\$*" in
  *notify-send*) echo "TOLD \$*" >&2; [[ -e $W/click ]] && echo restart; [[ ! -e $W/no-desktop ]] || { rm $W/no-desktop; exit 1; } ;;
  *logoutAndReboot*) echo KDE-RESTART; [[ ! -e $W/no-kde ]] ;;
esac
X
chmod +x "$W"/bin/*

env_file=$W/boot/grubenv log=$W/store/rejected.jsonl failed=0
image() { [[ $1 == null ]] && echo null || echo "{\"image\":{\"imageDigest\":\"sha256:$1\"}}"; }
# state booted staged rollback
state() { echo "{\"spec\":{\"image\":{\"image\":\"x/y:z\"}},\"status\":{\"booted\":$(image "$1"),\"staged\":$(image "$2"),\"rollback\":$(image "$3"),\"rollbackQueued\":${4:-null}}}" > "$W/status"; }
vars() { printf '%s\n' "$@" > "$env_file"; }
fresh() { rm -f "$W/orrery-stuck"; }
bh() { got=$(PATH=$W/bin:$PATH timeout 10 bash "$W/bh" "$@" 2>&1); code=$?; }
# want "what" exit-code text-in-output text-in-boot-variables   ("-" means don't look)
want() {
  local ok=1
  [[ $code == "$2" ]] || ok=0
  [[ $3 == - || $got == *"$3"* ]] || ok=0
  [[ $4 == - || $(xargs < "$env_file") == "$4" ]] || ok=0
  if ((ok)); then echo "PASS: $1"; else echo "FAIL: $1 (exit $code, said '$got', variables '$(xargs < "$env_file")')"; failed=1; fi
}
offer() { if [[ -n $1 ]]; then echo "sha256:$1" > "$W/offered"; else : > "$W/offered"; fi; }

vars; state A null null; bh arm; want "Nothing waiting: no count" 0 - ""
state A B null; bh arm; want "An update waiting: the count starts" 0 "3 starts" "boot_counter=3 boot_success=0"
vars greenboot_next_deployment_id=sha256:B; state B null A; bh settle; want "The update is running: nothing to record" 0 "" -
[[ ! -e $log ]] || { echo "FAIL: recorded a rejection for an update that's running"; failed=1; }
state A null B true; bh settle; want "The boot menu fell back: rejected, and left for greenboot to make permanent" 0 "Rejected sha256:B" "greenboot_next_deployment_id=sha256:B"
for q in null '"odd"'; do state A null B "$q"; bh settle; want "bootc doesn't say who starts next ($q): left for greenboot" 0 "" "greenboot_next_deployment_id=sha256:B"; done
vars greenboot_next_deployment_id=sha256:B fallback=1 boot_counter=0 boot_success=0; state A null B false
bh settle; want "We already went back: greenboot mustn't switch again" 0 "nothing left to do" "boot_success=0"
vars greenboot_next_deployment_id=sha256:N fallback=1 boot_counter=2 boot_success=0; state A null Z; bh settle
want "Never installed: the count is cleared" 0 "never installed" "boot_success=0"

vars greenboot_next_deployment_id=sha256:D boot_counter=1; state D null A; bh rejected; want "Starts left: not rejected yet" 0 "" -
vars greenboot_next_deployment_id=sha256:D; bh rejected; want "No count: not rejected" 0 "" -
vars greenboot_next_deployment_id=sha256:D boot_counter=0; echo "sign-in failed" > "$W/failed"; bh rejected
want "Last start failed: rejected with the reason" 0 "sign-in failed" -
bh rejected; [[ $(wc -l < "$log") == 2 ]]; code=$?; want "The same update is only recorded once" 0 - -

state A null null
offer B; bh update-allowed; want "A rejected update is skipped" 1 "already undid" -
offer C; bh update-allowed; want "A newer update is allowed" 0 "" -
offer ""; bh update-allowed; want "Offline: allowed" 0 "allowed" -
: > "$W/status"; offer B; bh update-allowed; want "bootc fails: allowed" 0 "allowed" -
echo "not json" > "$W/status"; bh update-allowed; want "bootc answers nonsense: allowed" 0 "allowed" -
state A null null

good=$(cat "$log")
printf '{"digest":"sha256:B","rea\n%s\n' "$(tail -1 <<< "$good")" > "$log"
offer B; bh update-allowed; want "The matching line is broken: allowed, and logged" 0 "Ignoring line 1" -
offer D; bh update-allowed; want "A broken line doesn't hide a good one after it" 1 "already undid" -
printf '%s\n"sha256:B"\n[]\n{"digest":null}\n{"digest":["sha256:B"]}\n\n\0garbage\n' "$(tail -1 <<< "$good")" > "$log"
offer B; bh update-allowed; want "Other odd lines: allowed" 0 "Ignoring line 2" -
printf '%s\n{"digest":"sha256:X","rea' "$(tail -1 <<< "$good")" > "$log" # cut off, with no line ending
vars greenboot_next_deployment_id=sha256:E boot_counter=0; state E null A; bh rejected; want "Adding after a cut-off line works" 0 "Rejected sha256:E" -
offer E; bh update-allowed; want "The added line is found" 1 "already undid" -
offer D; bh update-allowed; want "The earlier line is still found" 1 "already undid" -
[[ $(ls "$W/store") == rejected.jsonl ]]; code=$?; got=$(ls "$W/store"); want "No temporary files are left behind" 0 - -
mv "$W/bin" "$W/bin2"; mkdir "$W/bin"; cp "$W"/bin2/{bootc,skopeo} "$W/bin/"; printf '#!/usr/bin/env bash\nexit 5\n' > "$W/bin/jq"; chmod +x "$W/bin/jq"
bh update-allowed; want "jq itself fails: allowed" 0 "allowed" -
rm -r "$W/bin"; mv "$W/bin2" "$W/bin"

vars greenboot_next_deployment_id=sha256:E
echo activating > "$W/health"; bh deadline; want "Stuck before the checks: restarts" 0 "RESTART" -
echo active > "$W/health"; bh deadline; want "Checks passed: no restart" 0 "" -
[[ $got != *RESTART* ]] || failed=1
vars; echo inactive > "$W/health"; bh deadline; want "No update: no restart" 0 "" -
[[ $got != *RESTART* ]] || failed=1

# Stuck twice in a row goes back early. Only the same update, and only in a row.
note=$W/orrery-stuck once="Trying once more" back="Going back to the last good version"
noted() { if [[ $(cat "$note" 2>/dev/null) != "$1" ]]; then echo "FAIL: the note says '$(cat "$note" 2>/dev/null)', not '$1'"; failed=1; fi; }
echo 'decrement boot_counter' > "$W/boot/grub.cfg"; state E null A; echo activating > "$W/health"; rm -f "$note"
vars greenboot_next_deployment_id=sha256:E boot_counter=2 boot_success=0
bh deadline; want "Stuck once: says so, and keeps the count" 0 "$once" "greenboot_next_deployment_id=sha256:E boot_counter=2 boot_success=0"; noted "sha256:E 1"
bh announce; want "The next start says it's trying once more" 0 "$once" -
vars greenboot_next_deployment_id=sha256:E boot_counter=1 boot_success=0
bh deadline; want "Stuck twice in a row: no starts left, so the menu goes back" 0 "$back" "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"; noted "sha256:E 2"
[[ $got == *RESTART* && $got != *WENT-BACK* ]]; code=$?; want "The menu does the going back, after a restart" 0 - -
state A null E true; bh announce; want "The start that goes back says so" 0 "$back" -
bh tidy; want "Once the checks have run, the note is gone" 0 - -; noted ""
state E null A; vars greenboot_next_deployment_id=sha256:E boot_counter=2 boot_success=0
bh deadline; bh tidy; vars greenboot_next_deployment_id=sha256:E boot_counter=1 boot_success=0
bh deadline; want "Stuck, then a failed check, then stuck: not in a row, so the count is kept" 0 "$once" "greenboot_next_deployment_id=sha256:E boot_counter=1 boot_success=0"
echo "sha256:OLD 1" > "$note"; bh deadline; want "Another update got stuck before: starts from one" 0 "$once" -; noted "sha256:E 1"
rm "$note"; vars greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0
bh deadline; want "Stuck once on the last try: goes back anyway, and says so" 0 "$back" -
echo "sha256:E 1" > "$note"; state A E null; bh arm; want "A new update starts with a clean note" 0 "3 starts" -; noted ""
echo "sha256:OLD 1" > "$note"; vars greenboot_next_deployment_id=sha256:E; bh announce; want "A note about another update says nothing" 0 "" -; [[ -z $got ]] || { echo "FAIL: said $got"; failed=1; }
rm "$note"; mkdir "$note"; state E null A; vars greenboot_next_deployment_id=sha256:E boot_counter=2 boot_success=0; touch "$W/no-screen"
mkdir "$note/orrery-stuck.new"; bh deadline; want "The note can't be written and there's no screen: still restarts, with the full count" 0 RESTART "greenboot_next_deployment_id=sha256:E boot_counter=2 boot_success=0"
rm -rf "$note" "$W/no-screen"
echo 'blscfg' > "$W/boot/grub.cfg"; vars greenboot_next_deployment_id=sha256:E boot_counter=3 boot_success=0; rm -f "$W/counted"
bh deadline; want "The menu doesn't count, stuck once: one try used" 0 "$once" "greenboot_next_deployment_id=sha256:E boot_success=0 boot_counter=2"; rm "$W/counted"
[[ $got != *WENT-BACK* ]]; code=$?; want "And no going back yet" 0 - -
bh deadline; want "The menu doesn't count, stuck twice: Linux goes back" 0 WENT-BACK "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"
rm -f "$note" "$W/counted"

# A boot menu that doesn't count starts.
echo 'blscfg' > "$W/boot/grub.cfg"
lacks() { if [[ $got == *"$1"* ]]; then echo "FAIL: it shouldn't have said $1"; failed=1; fi; }
state E null A; echo failed > "$W/health"; rm -f "$W/counted"
vars greenboot_next_deployment_id=sha256:E boot_counter=3 boot_success=0
bh settle; want "The menu doesn't count: Linux uses up a start" 0 "2 left" "greenboot_next_deployment_id=sha256:E boot_success=0 boot_counter=2"
bh settle; want "Only once per start" 0 "left after this one: 2" "greenboot_next_deployment_id=sha256:E boot_success=0 boot_counter=2"
echo activating > "$W/health"; rm "$W/counted"; vars greenboot_next_deployment_id=sha256:E boot_counter=2
fresh; bh deadline; want "Stuck with a start left: restarts" 0 RESTART "greenboot_next_deployment_id=sha256:E boot_counter=1"; lacks WENT-BACK
fresh; rm "$W/counted"; bh deadline; want "Stuck on the last start: goes back" 0 WENT-BACK "greenboot_next_deployment_id=sha256:E boot_counter=0"
rm "$W/counted"; touch "$W/cant-go-back"; fresh; bh deadline; want "Going back fails: still restarts, to try again" 0 "RESTART" "greenboot_next_deployment_id=sha256:E boot_counter=0"; rm "$W/cant-go-back"; touch "$W/counted"
state A null E; bh deadline; want "Already back on the old version: no restart" 0 "" -; lacks RESTART
rm "$W/counted"; bh settle; want "No starts left: the count stays at 0" 0 "" "greenboot_next_deployment_id=sha256:E boot_counter=0"
echo 'decrement boot_counter' > "$W/boot/grub.cfg"; state E null A; vars greenboot_next_deployment_id=sha256:E boot_counter=2
bh settle; want "The menu counts: Linux leaves the count alone" 0 "" "greenboot_next_deployment_id=sha256:E boot_counter=2"
vars greenboot_next_deployment_id=sha256:E boot_counter=0
bh deadline; want "The menu counts: it does the going back" 0 RESTART -; lacks WENT-BACK
# Decided from the menu itself at every start, and only on a definite answer.
vars greenboot_next_deployment_id=sha256:E boot_counter=2; echo '# boot_counter is only mentioned' > "$W/boot/grub.cfg"
rm -f "$W/counted"; bh settle; want "The menu changed to one that doesn't count: Linux counts" 0 "1 left" "greenboot_next_deployment_id=sha256:E boot_counter=1"
for menu in missing empty; do
  rm -f "$W/counted" "$W/boot/grub.cfg"; [[ $menu == missing ]] || : > "$W/boot/grub.cfg"
  vars greenboot_next_deployment_id=sha256:E boot_counter=2
  bh settle; want "The menu file is $menu: Linux leaves the count alone" 0 "Couldn't read" "greenboot_next_deployment_id=sha256:E boot_counter=2"
  vars greenboot_next_deployment_id=sha256:E boot_counter=0
  bh deadline; want "The menu file is $menu: no going back from Linux" 0 RESTART -; lacks WENT-BACK
done

# A menu with a counter it can't save: Linux counts. One it can save, or that isn't certain: the menu counts.
state E null A; echo failed > "$W/health"
plain='decrement boot_counter
save_env boot_counter' fedora='decrement boot_counter
save_env -f "${env_block}" boot_counter'
# disk "what" menu filesystem device-types variables-besides-the-count expected-count
disk() {
  rm -f "$W/counted" "$W/fs" "$W/types"; echo "$2" > "$W/boot/grub.cfg"; echo "$3" > "$W/fs"; printf '%b' "$4" > "$W/types"
  vars $5 greenboot_next_deployment_id=sha256:E boot_counter=2; bh settle
  want "$1" 0 "left after this one: $6" -
}
disk "/boot on ext4: the menu counts" "$plain" ext2/ext3 'part\ndisk\n' "" 2
disk "/boot on btrfs: Linux counts" "$plain" btrfs 'part\ndisk\n' "" 1
disk "/boot on btrfs with greenboot's counter and Fedora's spot: Linux counts" "$plain" btrfs 'part\ndisk\n' env_block=512+1 1
disk "/boot on btrfs with Fedora's counter: the menu counts" "$fedora" btrfs 'part\ndisk\n' env_block=512+1 2
disk "/boot on btrfs with Fedora's counter but no spot: Linux counts" "$fedora" btrfs 'part\ndisk\n' "" 1
disk "/boot on LVM: Linux counts" "$plain" ext2/ext3 'lvm\npart\ndisk\n' "" 1
disk "/boot on RAID: Linux counts" "$plain" xfs 'raid1\npart\ndisk\n' "" 1
disk "An encrypted disk isn't LVM: the menu counts" "$plain" ext2/ext3 'crypt\npart\ndisk\n' "" 2
disk "The disk can't be identified: the menu counts" "$plain" "" "" "" 2
rm -f "$W/fs" "$W/types" "$W/counted"

# A password prompt. The stand-in for sleep notes each wait, and "answers" the prompt when it's been asked enough times.
cat > "$W/bin/sleep" <<X2
#!/usr/bin/env bash
echo "\$1" >> $W/sleeps
[[ \$1 == 480 && -e $W/ask-again ]] && { mv $W/ask-again $W/ask/ask.second; exit; }
[[ \$(grep -c '^5\$' $W/sleeps) -ge 3 ]] && rm -f $W/ask/ask.*
[[ \$1 == 480 && -e $W/finishes ]] && echo active > $W/health
exit 0
X2
chmod +x "$W/bin/sleep"; mkdir "$W/ask"
echo blscfg > "$W/boot/grub.cfg"; state E null A
prompt() { fresh; : > "$W/sleeps"; rm -f "$W/counted" "$W/finishes" "$W/ask-again" "$W"/ask/*; touch "$W/ask/ask.first"; echo activating > "$W/health"
  vars greenboot_next_deployment_id=sha256:E boot_counter=2; }
waits() { if [[ $(xargs < "$W/sleeps") != "$1" ]]; then echo "FAIL: waited '$(xargs < "$W/sleeps")', not '$1'"; failed=1; fi; }
prompt; touch "$W/finishes"; bh deadline; want "A password prompt, then it finishes: no restart" 0 "waiting for a password" "greenboot_next_deployment_id=sha256:E boot_counter=2"
lacks RESTART; waits "5 5 5 480"
prompt; bh deadline; want "A password prompt, then it's still stuck 8 minutes later: restarts" 0 RESTART "greenboot_next_deployment_id=sha256:E boot_counter=1"; waits "5 5 5 480 10"
prompt; touch "$W/ask-again" "$W/finishes"; bh deadline; want "A second prompt after the first: waits again" 0 "waiting for a password" -; lacks RESTART; waits "5 5 5 480 5 480"
prompt; rm "$W"/ask/*; touch "$W/ask/sck.other"; bh deadline; want "Other files there aren't a prompt: restarts" 0 RESTART -; waits "10"
prompt; vars boot_success=1; bh deadline; want "A prompt with no update: does nothing" 0 "" -; lacks RESTART; lacks waiting; waits ""

# The update timer check. The stand-in answers from three files: enabled, active, and a job waiting to start.
sed "s#/run/orrery-failed-check#$W/failed#" system_files/usr/lib/greenboot/check/required.d/10-update-timer.sh > "$W/timer-check"
cat > "$W/bin/systemctl" <<X3
#!/usr/bin/env bash
case \$1 in
  is-enabled) [[ -e $W/t-enabled ]] ;;
  is-active) [[ -e $W/t-active ]] ;;
  show) [[ -e $W/t-job ]] && echo 412 || echo ;;
esac
X3
printf '#!/usr/bin/env bash\nexit 0\n' > "$W/bin/sleep"
timer() { rm -f "$W"/t-*; for f; do touch "$W/t-$f"; done; got=$(PATH=$W/bin:$PATH bash "$W/timer-check" 2>&1); code=$?; }
timer enabled active; want "Update timer running: passes" 0 "" -
timer enabled job; want "Update timer waiting for the internet: passes" 0 "waiting to start" -
timer enabled; want "Update timer neither running nor waiting: fails" 1 "is off" -
timer active; want "Update timer switched off for next time: fails" 1 "is off" -

# The rule: no required check may depend on the internet. This catches the obvious ways; tests/boot-health.sh proves it.
# The one line that only names the update timer isn't using anything.
online=$(grep -nEw 'curl|wget|ping|skopeo|podman|dig|nslookup|getent|nm-online|network-online|nmcli|bootc|rpm-ostree' \
  system_files/usr/lib/greenboot/check/required.d/* | grep -vE ':[0-9]+:[[:space:]]*#' | grep -vE ':timer=bootc-fetch-apply-updates\.timer$')
[[ -z $online ]]; code=$?; got=$online; want "No required check uses the internet" 0 "" -

# Stuck, but someone is signed in: never restart. The stand-in for sleep lets the start finish after a long wait, which is
# also what ends each of these.
printf '#!/usr/bin/env bash\nif [[ $1 == show ]]; then cat %s/health; else echo "RESTART"; fi\n' "$W" > "$W/bin/systemctl"
mkdir -p "$W/sessions"
session() { rm -f "$W"/sessions/*; printf '%s\n' "UID=$(id -u)" "$@" > "$W/sessions/3"; }
signed_in() { # signed_in boot-variables...
  fresh; rm -rf "$W/ask"; rm -f "$W"/{counted,click,no-desktop,no-kde,start-failed}; echo activating > "$W/health"; state E null A; : > "$W/sleeps"
  echo 'decrement boot_counter' > "$W/boot/grub.cfg"; vars greenboot_next_deployment_id=sha256:E "$@"
  printf '#!/usr/bin/env bash\necho "$1" >> %s/sleeps\n[[ $1 == 30 ]] && echo %s > %s/health\nexit 0\n' "$W" "${ends:-failed}" "$W" > "$W/bin/sleep"
  session CLASS=user TYPE=wayland STATE=active ACTIVE=1
}
signed_in boot_counter=2 boot_success=0
bh deadline; want "Someone signed in: told, not restarted, and the count is kept" 0 "This update didn't start properly" "greenboot_next_deployment_id=sha256:E boot_counter=2 boot_success=0"
lacks RESTART; lacks SCREEN; noted "sha256:E 1"; [[ -e $W/start-failed ]] || { echo "FAIL: not marked as failed"; failed=1; }
bh update-allowed; want "Until it restarts, no other update replaces the last good version" 1 "last good one" -
bh tidy; noted "sha256:E 1" # shutting down a stuck start doesn't forget it
rm "$W/start-failed" "$W"/sessions/*; echo activating > "$W/health"; vars greenboot_next_deployment_id=sha256:E boot_counter=1 boot_success=0
bh deadline; want "The next start gets stuck too, with nobody there: goes back" 0 RESTART "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"
signed_in boot_counter=1 boot_success=0; echo "sha256:E 1" > "$note"
bh deadline; want "Signed in on the second stuck start: the next start goes back" 0 "not restarting" "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"; lacks RESTART
signed_in boot_counter=2 boot_success=0; touch "$W/click"
bh deadline; want "Restart pressed: the next start goes back, and KDE restarts" 0 KDE-RESTART "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"; noted "sha256:E 2"
signed_in boot_counter=2 boot_success=0; touch "$W/click" "$W/no-kde"; bh deadline; want "KDE can't restart: systemd does" 0 RESTART -
signed_in boot_counter=2 boot_success=0; touch "$W/no-desktop"; bh deadline; want "The desktop wasn't ready: tells them again" 0 TOLD -
[[ $(grep -o TOLD <<< "$got" | wc -l) == 2 ]] || { echo "FAIL: told them $(grep -o TOLD <<< "$got" | wc -l) times, not 2"; failed=1; }
signed_in boot_counter=2 boot_success=0; echo blscfg > "$W/boot/grub.cfg"; touch "$W/click"
bh deadline; want "Restart pressed where the menu can't count: Linux goes back" 0 WENT-BACK "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"
ends=active signed_in boot_counter=2 boot_success=0
bh deadline; want "It finishes after all: not a failed start" 0 "finished after all" -; noted ""; [[ ! -e $W/start-failed ]] || { echo "FAIL: still marked as failed"; failed=1; }
ends=active signed_in boot_counter=2 boot_success=0; echo blscfg > "$W/boot/grub.cfg"; echo "sha256:E 1" > "$note"; state E null A true
bh deadline; want "It finishes after all, with going back already set: that's undone" 0 WENT-BACK -
for other in "CLASS=greeter TYPE=wayland STATE=active" "CLASS=user TYPE=tty STATE=active" "CLASS=user TYPE=wayland STATE=closing"; do
  signed_in boot_counter=2 boot_success=0; session $other
  bh deadline; want "Nobody signed in to a desktop ($other): restarts" 0 RESTART -; lacks TOLD
done
signed_in boot_counter=2 boot_success=0; mv "$W/sessions/3" "$W/late"
printf '#!/usr/bin/env bash\n[[ $1 == 10 ]] && mv %s/late %s/sessions/3\n[[ $1 == 30 ]] && echo failed > %s/health\nexit 0\n' "$W" "$W" "$W" > "$W/bin/sleep"
bh deadline; want "They sign in during the last ten seconds: not restarted" 0 TOLD -; lacks RESTART

# A check failed while someone is signed in. These never end by themselves, so the stand-in for sleep stops them.
check_failed() { # check_failed boot-variables...
  signed_in "$@"; rm -f "$W/checks-failed"; echo "sign-in failed" > "$W/failed"; rm -f "$log"
  printf '#!/usr/bin/env bash\n[[ $1 == 30 ]] && kill $PPID\nexit 0\n' > "$W/bin/sleep"
}
printf '#!/usr/bin/env bash\ncase $1 in show) cat %s/health ;; stop) echo "STOPPED $2"; echo failed > %s/health ;; *) echo RESTART ;; esac\n' "$W" "$W" > "$W/bin/systemctl"
kept="greenboot_next_deployment_id=sha256:E boot_counter=2 boot_success=0"
check_failed boot_counter=2 boot_success=1
bh signed-in; want "Someone is signed in: greenboot is held" 0 "" -
bh checks-failed; want "A failed check, signed in: greenboot is stopped and the count is kept" 143 "STOPPED greenboot-healthcheck.service" "$kept"
lacks RESTART; lacks WENT-BACK; noted ""; [[ $got == *TOLD* && -e $W/start-failed ]] || { echo "FAIL: not told, or not marked as failed"; failed=1; }
bh update-allowed; want "No other update replaces the last good version meanwhile" 1 "last good one" -
echo activating > "$W/health"; bh deadline; want "The time limit does nothing after that" 0 "" "$kept"; lacks TOLD; lacks RESTART
check_failed boot_counter=2 boot_success=0; echo "sha256:E 1" > "$note"; bh checks-failed; noted "" # not two stuck starts in a row
check_failed boot_counter=2 boot_success=0; touch "$W/click"
bh checks-failed; want "Restart pressed after a failed check: the next start goes back" 143 KDE-RESTART "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"; noted "sha256:E 2"
[[ $(jq -r .reason "$log") == "sign-in failed" ]]; code=$?; got=$(cat "$log"); want "And the check that failed is recorded" 0 - -
check_failed boot_counter=2 boot_success=0; touch "$W/click"; echo blscfg > "$W/boot/grub.cfg"
bh checks-failed; want "Restart pressed where the menu can't count: Linux goes back" 143 WENT-BACK -
check_failed boot_counter=0 boot_success=0; bh checks-failed; want "The last start: the next one goes back" 143 TOLD "greenboot_next_deployment_id=sha256:E boot_counter=0 boot_success=0"; lacks WENT-BACK; noted "sha256:E 2"
check_failed boot_counter=0 boot_success=0; echo blscfg > "$W/boot/grub.cfg"; bh checks-failed; want "The last start, where the menu can't count: Linux goes back" 143 WENT-BACK -; lacks RESTART
check_failed boot_counter=2; vars boot_success=0; bh checks-failed; want "No update to undo: not restarted, and nothing is claimed" 0 "nothing to offer" "boot_success=0"; lacks TOLD; lacks RESTART
[[ ! -e $W/start-failed ]] || { echo "FAIL: marked as failed, which would stop updates"; failed=1; }
check_failed boot_counter=2 boot_success=0; touch "$W/start-failed"; bh checks-failed; want "Already asked because it was late: not asked twice" 0 STOPPED "$kept"; lacks TOLD
check_failed boot_counter=2; rm "$W"/sessions/*; bh signed-in; want "Nobody signed in: greenboot restarts, as before" 1 "" -
rm -rf "$W/sessions" "$W/start-failed" "$W/checks-failed"; fresh

vars boot_counter=0 boot_success=0; bh tidy; want "Gave up with no update behind it: the count is cleared" 0 "Staying" "boot_success=0"
vars boot_counter=0 greenboot_next_deployment_id=sha256:E; bh tidy; want "Gave up on an update: the count is left for greenboot" 0 "" "boot_counter=0 greenboot_next_deployment_id=sha256:E"
vars boot_counter=2; bh tidy; want "Tries left: the count is left alone" 0 "" "boot_counter=2"
exit "$failed"
