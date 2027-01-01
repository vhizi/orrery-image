#!/usr/bin/env bash
# Does a bad update undo itself? Runs good and deliberately broken updates in a throwaway virtual machine.
# Usage: tests/boot-health.sh path/to/disk.qcow2 output-folder
# MACHINE=new: the disk is a fresh install of the 'start' version. MACHINE=existing: it's stock Kinoite, which this
# switches to Orrery, so its boot menu is older than greenboot.
# The updates (start, good, broken-service, stuck, crash, fixed) must be in a registry on this machine, at
# localhost:5000/orrery:VERSION. GREENBOOT=off switches greenboot off first, to prove this test notices.
# HELD=yes only tests a good update that's held for 9 minutes before Orrery itself starts, like at a disk password prompt.
# Needs qemu, OVMF, socat, jq, skopeo, ssh and /dev/kvm.
set -euo pipefail

base=$(realpath "$1")
mkdir -p "$2"
out=$(realpath "$2")
machine=${MACHINE:?set it to new or existing}
# SCENARIO: which update to test after the good one: good (many starts), broken-service, stuck, signed-in (stuck while
# someone is signed in), restart-button (the same, and they press Restart), failed-signed-in and failed-restart-button (a
# check fails while someone is signed in, the same two ways), crash, or later (a newer
# version, then a failure with no update behind it). Each has its own machine, so one failure can't confuse the next.
scenario=${SCENARIO:-good}
work=$(mktemp -d "${WORKDIR:-$PWD}/vmtest.XXXXXX")
results=$out/results.txt
failed=0
: > "$results"
offered=10.0.2.2:5000/orrery:offered # how the virtual machine sees the registry

say() { printf '[%4ds] %s\n' "$SECONDS" "$*" | tee -a "$results"; }
check() {
  local what=$1; shift
  if "$@"; then say "PASS: $what"; else say "FAIL: $what"; failed=1; fi
}
die() { say "FAIL: $*"; exit 1; }
is() { [[ $1 == "$2" ]] || { echo "  expected '$2', got '$1'"; return 1; }; }

# KEY: a throwaway key a new install was given. On its very first start, a key handed over from outside can't be put in
# place, because root's folder doesn't exist until that start makes it.
if [[ -n ${KEY:-} ]]; then install -m600 "$KEY" "$work/key"; cp "$KEY.pub" "$work/key.pub"
else ssh-keygen -q -t ed25519 -N '' -C throwaway -f "$work/key"; fi
password=$(openssl rand -hex 6)
guest() {
  ssh -n -i "$work/key" -p 2222 -o IdentitiesOnly=yes -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 \
    -o ServerAliveInterval=10 -o ServerAliveCountMax=3 root@127.0.0.1 "$@"
}
monitor() { echo "$1" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null 2>&1 || true; }
shot() { monitor "screendump $out/$1.png -f png"; sleep 1; }
type_line() {
  local i
  for ((i = 0; i < ${#1}; i++)); do monitor "sendkey ${1:i:1}"; sleep 0.2; done
  monitor "sendkey ret"
}
boot_id() { guest cat /proc/sys/kernel/random/boot_id 2>/dev/null || true; }
version() { guest cat /usr/share/orrery-test 2>/dev/null || true; }
digest() { skopeo inspect --tls-verify=false --format '{{.Digest}}' "docker://localhost:5000/orrery:$1"; }
offer() { skopeo copy -q --preserve-digests --src-tls-verify=false --dest-tls-verify=false \
  "docker://localhost:5000/orrery:$1" docker://localhost:5000/orrery:offered; }

# settle old-start seconds   Wait for a start other than old-start that has finished, and is still there 20s later.
settle() {
  local old=$1 end=$((SECONDS + $2)) now= last= next_shot=$((SECONDS + 120))
  while ((SECONDS < end)); do
    kill -0 "$vm" 2>/dev/null || die "the virtual machine stopped"
    now=$(guest 'case $(systemctl is-system-running) in running | degraded) cat /proc/sys/kernel/random/boot_id ;; esac' 2>/dev/null) || true
    [[ -n $now && $now != "$old" && $now == "$last" ]] && return
    last=$now
    if ((SECONDS >= next_shot)); then shot "waiting-$SECONDS"; next_shot=$((SECONDS + 120)); fi
    sleep 20
  done
  shot "not-settled-$SECONDS"
  # Say why: can't get in, or in but still starting?
  guest 'systemctl is-system-running; systemctl list-jobs --no-pager; systemctl --failed --no-pager' > "$out/not-settled.txt" 2>&1 || true
  return 1
}
restart() { local id; id=$(boot_id); guest systemctl reboot || true; settle "$id" "${1:-600}"; }
# keep name   Save what the running system knows about its starts.
keep() {
  guest 'for c in "cat /usr/share/orrery-test" "grub2-editenv /boot/grub2/grubenv list" "bootc status" \
    "cat /var/lib/orrery/boot-health/rejected.jsonl" "journalctl --list-boots --no-pager" "cat /proc/cmdline" \
    "systemctl --failed --no-pager" "findmnt /boot" "grep -n boot_counter /boot/grub2/grub.cfg" "ls -l /boot/grub2"; do echo "### $c"; $c 2>&1; echo; done
    echo "### health journal"; journalctl --no-pager -o short-iso -u "greenboot*" -u "orrery-*" -u bootc-fetch-apply-updates' \
    > "$out/$1.txt" 2>/dev/null || true
}
finish() {
  local code=$?
  set +e
  shot last-screen
  keep last
  [[ -n ${vm:-} ]] && kill "$vm" 2>/dev/null
  rm -rf "$work"
  say "Finished with exit code $code"
}
trap finish EXIT

qemu-img create -q -f qcow2 -F qcow2 -b "$base" "$work/disk.qcow2" 80G
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"
sshd_on=$(printf '[Unit]\nWants=sshd.service\n' | base64 -w0)
qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive file="$work/disk.qcow2",if=virtio,discard=unmap \
  -nic user,id=net0,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-rng-pci -vga virtio -display none \
  -smbios "type=11,value=io.systemd.credential.binary:ssh.authorized_keys.root=$(base64 -w0 < "$work/key.pub")" \
  -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$sshd_on" \
  -serial "file:$out/serial.log" -monitor "unix:$work/monitor,server,nowait" \
  -device qemu-xhci -device usb-tablet -qmp "unix:$work/qmp,server,nowait" &
vm=$!

# slow on|off   Squeeze the machine's four processors onto one of the runner's, to act like a slow start.
slow() { taskset -apc "$([[ $1 == on ]] && echo 0 || echo "0-$(($(nproc) - 1))")" "$vm" > /dev/null; }

# prepare   For this throwaway machine only: a test account that has finished KDE's setup, permission to use the registry
# on the test runner, and something of the user's that must survive.
prepare() {
  guest "set -e
    useradd -m -G wheel tester; echo 'tester:$password' | chpasswd
    mkdir -p /etc/containers/registries.conf.d
    touch /etc/plasma-setup-done
    rm -f /etc/plasmalogin.conf.d/99-plasma-setup.conf /etc/sddm.conf.d/99-plasma-setup.conf
    printf '[[registry]]\nlocation = \"10.0.2.2:5000\"\ninsecure = true\n' > /etc/containers/registries.conf.d/99-test.conf
    echo 'my settings' > /etc/orrery-test-setting
    echo 'my file' > /home/tester/keep.txt; chown tester: /home/tester/keep.txt" > "$out/prepare.txt" 2>&1 \
    || die "couldn't prepare the machine (see prepare.txt)"
}
offer start
if [[ $machine == new ]]; then
  say "== 1. A new install of Orrery with the health check =="
  settle none 600 || die "Orrery didn't start"
  guest 'journalctl -b --no-pager -o short-monotonic | grep -E "tmpfiles.*(root|ssh)|roothome"; ls -laZ /root /var/roothome/.ssh' > "$out/first-start-key.txt" 2>&1 || true
  check "The very first start passed its checks without restarting" is "$(guest 'journalctl --list-boots --no-pager -q | wc -l')" 1
  prepare
else
  say "== 1. From stock Kinoite to Orrery with the health check =="
  settle none 600 || die "Kinoite didn't start"
  guest 'set -e
    part=$(findmnt -no SOURCE /var | sed "s/\[.*//"); disk=/dev/$(lsblk -no PKNAME "$part"); num=${part##*[!0-9]}
    echo ", +" | sfdisk --no-reread --force -N "$num" "$disk"; partx -u "$disk"
    case $(findmnt -no FSTYPE /var) in
      btrfs) btrfs filesystem resize max /var ;; xfs) xfs_growfs /var ;; ext4) resize2fs "$part" ;;
    esac' > "$out/grow-disk.txt" 2>&1 || die "couldn't grow the disk"
  prepare
  # Make the next start a real one: this disk treats every start as its first.
  guest "rm -f /boot/ignition.firstboot
    rpm-ostree kargs --delete-if-present=ignition.firstboot --delete-if-present=systemd.condition-first-boot=true" \
    > "$out/first-start.txt" 2>&1 || die "couldn't end the first start (see first-start.txt)"
  restart || die "Kinoite didn't restart"
  guest "bootc switch $offered" > "$out/switch.txt" 2>&1 || die "couldn't switch (see switch.txt)"
fi
restart || die "Orrery didn't start"
keep 1-start
shot 1-start
check "The starting version is running" is "$(version)" start
check "This start isn't treated as a first start" guest '! grep -Eq "ignition.firstboot|condition-first-boot" /proc/cmdline'
check "The start-up checks passed" guest 'systemctl is-active greenboot-healthcheck.service'
check "Fedora's own way of marking a start as good is off" guest 'test "$(readlink /etc/systemd/user/grub-boot-success.timer)" = /dev/null'
menu_counts=no
if guest 'grep -q "decrement boot_counter" /boot/grub2/grub.cfg'; then menu_counts=yes; fi
say "NOTE: this machine's boot menu counts starts: $menu_counts"
if [[ $machine == new ]]; then check "A new install's boot menu counts starts" is "$menu_counts" yes; fi
say "NOTE: the boot settings file is on $(guest 'stat -f -c %T /boot/grub2/grubenv')"
if [[ ${LAYOUT:-normal} == btrfs-boot ]]; then
  check "The boot settings file really is on btrfs" is "$(guest 'stat -f -c %T /boot/grub2/grubenv')" btrfs
  menu_counts=no # it has a counter, but can't save it
fi
if [[ ${GREENBOOT:-on} == off ]]; then
  say "NOTE: greenboot and Orrery's own part are switched off for this run"
  # greenboot's trigger is emptied, not masked: installing any update requires it, so masking it stops updates.
  guest 'systemctl mask greenboot-healthcheck.service orrery-update-trial.service orrery-boot-settle.service \
    orrery-boot-deadline.timer && systemctl stop orrery-boot-deadline.timer
    mkdir -p /etc/systemd/system/greenboot-set-rollback-trigger.service.d
    printf "[Service]\nExecStop=\nExecStart=/usr/bin/true\n" > /etc/systemd/system/greenboot-set-rollback-trigger.service.d/off.conf
    systemctl daemon-reload' || die "couldn't switch it off"
fi

# update version   Install it the way a machine would, and restart into it.
update() {
  offer "$1"
  guest 'bootc upgrade' > "$out/update-$1.txt" 2>&1 || die "couldn't install '$1' (see update-$1.txt)"
  is "$(guest bootc status --json | jq -r .status.staged.image.imageDigest)" "$(digest "$1")" || die "'$1' isn't waiting"
  before=$(boot_id)
  since=$SECONDS
  since_time=$(date +%s)
  guest systemctl reboot || true
}
sign_in() {
  type_line "$password"
  sleep 60
  guest 'pgrep -u tester -x plasmashell && pgrep -u tester -x kwin_wayland' >/dev/null
}
# undone version reason   Everything that must be true after that update undid itself, with nobody helping.
undone() {
  local bad=$1 bad_digest end=$((SECONDS + 1200))
  bad_digest=$(digest "$bad")
  while ((SECONDS < end)); do
    settle "$before" 120 && [[ $(version) == good ]] && break
  done
  say "Took $((SECONDS - since)) seconds from restarting into '$bad'"
  keep "after-$bad"
  check "[$bad] It went back by itself" is "$(version)" good
  check "[$bad] To exactly the version from before" \
    is "$(guest bootc status --json | jq -r .status.booted.image.imageDigest)" "$(digest good)"
  check "[$bad] The version that works is what starts next time" \
    is "$(guest bootc status --json | jq -r .status.rollbackQueued)" false
  check "[$bad] The start-up checks passed" guest 'systemctl is-active greenboot-healthcheck.service'
  check "[$bad] The count is cleared" guest '! grub2-editenv /boot/grub2/grubenv list | grep -E "^(boot_counter|greenboot_next)"'
  check "[$bad] No write to the boot settings was lost" \
    is "$(guest "journalctl --since @$since_time --no-pager -q -o cat | grep -cE 'Failed to (un)?set grubenv|start the count'")" 0
  check "[$bad] The reason is recorded" \
    is "$(guest cat /var/lib/orrery/boot-health/rejected.jsonl | jq -r --arg d "$bad_digest" 'select(.digest == $d) | .reason')" "$2"
  check "[$bad] Settings are unchanged" guest 'grep -qx "my settings" /etc/orrery-test-setting'
  check "[$bad] The user's file is unchanged" guest 'grep -qx "my file" /home/tester/keep.txt'
  check "[$bad] The update timer is on" guest 'systemctl is-active bootc-fetch-apply-updates.timer'
  guest 'systemctl start bootc-fetch-apply-updates.service' || true
  check "[$bad] The automatic updater doesn't install it again" \
    is "$(guest bootc status --json | jq -r '.status.staged.image.imageDigest // "nothing waiting"')" "nothing waiting"
  check "[$bad] Signing in reaches the desktop" sign_in
  shot "after-$bad"
  check "[$bad] It restarts" restart
  check "[$bad] And it's still the version that works" is "$(version)" good
  check "[$bad] The user is told" guest 'test -s /home/tester/.local/state/orrery/boot-health-told'
}

updaters() { guest "$(cat "$(dirname "$0")/updaters.sh")"; }
# clean version   That good update started once, passed, and nothing went wrong.
clean() {
  local health
  sleep 60 # long enough for a wrongly timed restart to show
  settle none 600 || die "'$1' didn't stay up"
  keep "2-$1"
  health=$(guest "journalctl -u greenboot-healthcheck.service --since @$since_time -o cat --no-pager")
  check "[$1] The good update stays" is "$(version)" "$1"
  check "[$1] One start, and no restarts" is "$(($(guest 'journalctl --list-boots --no-pager -q | wc -l') - starts))" 1
  check "[$1] The checks passed" is "$(grep -c 'health-check passed' <<< "$health")" 1
  check "[$1] No check failed" is "$(grep -cE 'Greenboot error|required script error' <<< "$health")" 0
  check "[$1] There's one automatic updater, bootc's" is "$(updaters)" bootc-fetch-apply-updates.timer
  check "[$1] Nothing was rejected" guest 'test ! -e /var/lib/orrery/boot-health/rejected.jsonl'
}
if [[ ${HELD:-no} == yes ]]; then
  say "== 2. A good update, held for 9 minutes before Orrery itself starts =="
  starts=$(guest 'journalctl --list-boots --no-pager -q | wc -l')
  update held
  settle "$before" 1200 || die "the held update didn't start"
  held=$(($(guest systemctl show -P UserspaceTimestampMonotonic) / 1000000))
  say "NOTE: Orrery itself started $held seconds after power-on"
  check "[held] It really was held for 9 minutes" test "$held" -ge 540
  clean held

  say "== 3. A good update, waiting at a password prompt past the time limit =="
  starts=$(guest 'journalctl --list-boots --no-pager -q | wc -l')
  update prompt
  settle "$before" 900 || die "the update with a password prompt didn't start"
  check "[prompt] The time limit passed during the prompt, and it waited" \
    guest 'journalctl -b -u orrery-boot-deadline.service -o cat --no-pager | grep -q "waiting for a password"'
  clean prompt
  exit "$failed"
fi

# No required check may depend on the internet. The network cable is out from before the start until well after the
# checks have finished: longer than every wait in them, so a wrong check would fail, restart, and show up here.
if [[ $scenario != good && ${GREENBOOT:-on} == on ]]; then
  say "== 2. A good update =="
  update good
  settle "$before" 900 || die "the good update didn't start"
  is "$(version)" good || die "the good update was undone"
else
say "== 2. A good update, with the network cut for its whole first start =="
starts=$(guest 'journalctl --list-boots --no-pager -q | wc -l')
update good
monitor "set_link net0 off"
sleep 300
shot 2-offline
back_online=$(date +%s)
monitor "set_link net0 on"
settle "$before" 300 || die "the good update didn't start"
if ! is "$(version)" good; then keep 2-good; die "[offline] The good update was undone, so nothing after this would mean much"; fi
say "PASS: [offline] The good update stays"
check "[offline] One start, and no restarts" is "$(($(guest 'journalctl --list-boots --no-pager -q | wc -l') - starts))" 1
check "[offline] It really had no network until the cable went back in" \
  is "$(guest "journalctl -b -u NetworkManager --until @$((back_online - 2)) --no-pager -q -o cat | grep -cE 'new lease|CONNECTED_GLOBAL'")" 0
sleep 10
check "[offline] And had one after that, so the line above means something" \
  guest "journalctl -b -u NetworkManager --since @$((back_online - 2)) --no-pager -q -o cat | grep -qE 'new lease|CONNECTED_GLOBAL'"
if [[ ${GREENBOOT:-on} == on ]]; then
  offline=$(guest "journalctl -b -u greenboot-healthcheck.service --until @$back_online -o cat --no-pager -q")
  check "[offline] The checks passed while the cable was out" is "$(grep -c 'health-check passed' <<< "$offline")" 1
  check "[offline] No check failed" is "$(grep -cE 'Greenboot error|required script error' <<< "$offline")" 0
  check "[offline] Nothing was rejected" guest 'test ! -e /var/lib/orrery/boot-health/rejected.jsonl'
fi
if [[ ${GREENBOOT:-on} == on ]]; then
  # Undoing a good update is as bad as keeping a broken one. That was start 1, offline. Four more, two of them slow.
  for start in 2 3 4 5; do
    if ((start == 4)); then slow on; say "NOTE: starts 4 and 5 run on a quarter of the processor"; fi
    restart 900 || die "the good update didn't start (start $start)"
  done
  slow off
  health=$(guest "journalctl -u greenboot-healthcheck.service --since @$since_time -o cat --no-pager")
  check "[good] Five starts, and no extra restarts" is "$(($(guest 'journalctl --list-boots --no-pager -q | wc -l') - starts))" 5
  check "[good] The checks passed all five times" is "$(grep -c 'health-check passed' <<< "$health")" 5
  check "[good] No check failed" is "$(grep -cE 'Greenboot error|required script error' <<< "$health")" 0
  check "[good] It's still the good update" is "$(version)" good
  check "[good] Nothing was rejected" guest 'test ! -e /var/lib/orrery/boot-health/rejected.jsonl'
  check "[good] The start-up checks passed" guest 'systemctl is-active greenboot-healthcheck.service'
  check "[good] The count is cleared" guest '! grub2-editenv /boot/grub2/grubenv list | grep -E "^(boot_counter|greenboot_next)"'
fi

fi
keep 2-good
if [[ $scenario == good && ${GREENBOOT:-on} == on ]]; then
  # An automatic mount on /boot would unmount it when idle, and stop everything that installs and counts updates.
  # greenboot's own shutdown service only starts once an update is waiting, so it isn't in this list.
  both_on='systemctl is-active -q orrery-update-trial.service && systemctl is-active -q greenboot-healthcheck.service'
  # greenboot alone marks good starts now, and the boot menu must look the same as with Fedora's timer.
  marked='grub2-editenv /boot/grub2/grubenv list | grep -qx boot_success=1'
  check "[good] greenboot marked the start as good, with nobody signed in" \
    guest "! loginctl list-sessions --no-legend | grep -qw tester && $marked"
  guest 'cat /boot/grub2/grub.cfg; echo "### grubenv"; grub2-editenv /boot/grub2/grubenv list' > "$out/boot-menu.txt" 2>&1 || true
  id=$(boot_id)
  mkdir -p "$out/menu"
  guest systemctl reboot || true
  for n in $(seq -w 120); do monitor "screendump $out/menu/$n.png -f png"; sleep 0.3; done # looked at by a person
  settle "$id" 600 || die "the good update didn't start again"
  check "[good] And again on the next start" guest "$marked"
  id=$(boot_id)
  sleep 240
  check "[good] After a few idle minutes, /boot is still mounted normally" guest '! systemctl is-active -q boot.automount && test -s /boot/grub2/grub.cfg'
  check "[good] And the parts that install and count updates are still on" \
    guest "$both_on"
  check "[good] On the same start" is "$(boot_id)" "$id"
  update start
  settle "$before" 600 || true
  check "[good] An update installed after that really arrives" is "$(version)" start
  if [[ ${LAYOUT:-normal} == btrfs-boot ]]; then
    say "== 3. With that automatic mount put back, this test must notice =="
    guest 'cp /run/systemd/generator.late/boot.automount /etc/systemd/system/boot.automount' \
      || die "systemd didn't make an automatic mount for /boot, so there's nothing to put back"
    restart || die "it didn't start with the automatic mount"
    check "The automatic mount is back" guest 'systemctl is-active boot.automount'
    check "And everything is on at first" guest "$both_on"
    sleep 240
    check "After a few idle minutes, they've been stopped" guest "! { $both_on; }"
  fi
  exit "$failed"
fi

if [[ ${GREENBOOT:-on} == off ]]; then
  say "== 3. With greenboot off, a broken update must NOT undo itself =="
  update broken-service
  settle "$before" 600 || true
  sleep 60
  keep after-broken-service
  check "Without greenboot, the broken update is still running" is "$(version)" broken-service
  exit "$failed"
fi

case $scenario in
broken-service)
say "== 3. A required service fails =="
update broken-service
undone broken-service "orrery-test-broken.service isn't running."
# The count starts at 3. One try per start leaves 2, 1, 0. If the boot menu and Linux both counted, numbers would be missing.
left=$(guest "journalctl -u orrery-boot-settle.service --since @$since_time -o cat --no-pager" | sed -n 's/^Starts left after this one: //p' | xargs)
check "[broken-service] Each failed start used up exactly one try" is "$left" "2 1 0"
linux=$(guest "journalctl -u orrery-boot-settle.service --since @$since_time -o cat --no-pager" | grep -c "counted this one" || true)
if [[ $menu_counts == yes ]]; then
  check "[broken-service] Only the boot menu did the counting" is "$linux" 0
else
  check "[broken-service] Only Linux did the counting" is "$linux" 3
fi

;;
stuck)
say "== 3. It gets stuck before the checks =="
update stuck
(for n in $(seq -w 60); do shot "stuck-$n"; sleep 15; done) & shots=$! # what's on the screen meanwhile
undone stuck "It didn't get as far as the start-up checks."
kill "$shots" 2>/dev/null || true
said=$(guest "journalctl -u orrery-boot-deadline.service -u orrery-boot-announce.service --since @$since_time -o cat --no-pager -q")
check "[stuck] It went back after two stuck starts" is "$(grep -c "didn't finish starting in time" <<< "$said")" 2
check "[stuck] It said it was trying once more, before the restart and after it" is "$(grep -c 'Trying once more' <<< "$said")" 2
check "[stuck] Then that it was going back, before the restart and after it" is "$(grep -c 'Going back to the last good version' <<< "$said")" 2
say "NOTE: $(grep -c '^On screen' <<< "$said" || true) of those 4 were shown on the start-up screen"
check "[stuck] Nothing is left behind" guest 'test ! -e /boot/orrery-stuck'

;;
signed-in | restart-button | failed-signed-in | failed-restart-button)
if [[ $scenario == failed-* ]]; then
  say "== 3. A check fails, but someone has signed in =="
  bad=broken-signed-in unit=orrery-checks-failed.service reason="orrery-test-broken.service isn't running."
else
  say "== 3. It gets stuck, but someone has signed in =="
  bad=stuck-signed-in unit=orrery-boot-deadline.service reason="It didn't get as far as the start-up checks."
fi
update "$bad"
# This start never finishes, so wait for the sign-in screen rather than for the start.
for _ in $(seq 60); do
  [[ $(version) == "$bad" ]] && guest 'grep -qs "^CLASS=greeter" /run/systemd/sessions/*' && break
  sleep 2
done
sleep 10
check "They can sign in" sign_in
stuck_id=$(boot_id) desktop=$(guest pgrep -u tester -x plasmashell)
asker_log() { guest "journalctl -b -u $unit -o cat --no-pager -q"; }
for _ in $(seq 60); do
  if grep -qi "someone is signed in" <<< "$(asker_log)"; then break; fi
  sleep 5
done
check "It noticed while they were signed in, and didn't restart" grep -qi "someone is signed in, so not restarting" <<< "$(asker_log)"
sleep 15
shot told
check "They're asked, with the button" guest 'pgrep -u tester -af "notify-send.*--action=restart=Restart.*This update didn.t start properly"'
check "This start counts as failed" guest 'test -e /run/orrery-start-failed'
if [[ $scenario == failed-* ]]; then
  check "greenboot has stopped, without passing" is "$(guest 'systemctl show -P ActiveState greenboot-healthcheck.service')" failed
  check "A failed check isn't noted as a stuck start" guest 'test ! -e /boot/orrery-stuck'
else
  check "It's noted as a stuck start" guest 'grep -q " 1$" /boot/orrery-stuck'
fi
check "The count is kept" is "$(guest 'grub2-editenv /boot/grub2/grubenv list' | sed -n 's/^boot_counter=//p')" 2
check "No other update replaces the last good version meanwhile" guest '! /usr/libexec/orrery/boot-health update-allowed'
if [[ $scenario == *signed-in ]]; then
  sleep 120
  shot two-minutes-later
  check "Two minutes later, it still hasn't restarted" is "$(boot_id)" "$stuck_id"
  check "And their desktop never went away" is "$(guest pgrep -u tester -x plasmashell)" "$desktop"
  # Fedora would mark it as good by now, and then the boot menu wouldn't count it.
  check "Nothing has marked this start as good" guest '! grub2-editenv /boot/grub2/grubenv list | grep -qx boot_success=1'
  say "They restart it themselves, without the button. It goes wrong again, with nobody signed in"
  guest systemctl reboot || true
else
  # Nobody tells the test where the button is, so click across the corner where KDE shows notifications, from the bottom.
  pressed=no
  while read -r x y; do
    python3 "$(dirname "$0")/boot-health/click.py" "$work/qmp" "$x" "$y"
    if asker_log 2>/dev/null | grep -q "Restart chosen"; then pressed=yes; break; fi
  done < <(for y in $(seq 745 -12 600); do for x in $(seq 1250 -45 940); do echo "$x $y"; done; done)
  shot pressed
  check "Pressing Restart works (at $x,$y)" is "$pressed" yes
fi
undone "$bad" "$reason"
if [[ $scenario == failed-* ]]; then
  left=$(guest "journalctl -u orrery-boot-settle.service --since @$since_time -o cat --no-pager" | sed -n 's/^Starts left after this one: //p' | xargs)
  by_itself=$(guest "journalctl -u greenboot-healthcheck.service --since @$since_time -o cat --no-pager -q" | grep -c 'restarting the system' || true)
  failed_starts=$(guest "journalctl -u greenboot-healthcheck.service --since @$since_time -o json --output-fields=_BOOT_ID --no-pager -q -g 'required health-check failed'" | jq -r ._BOOT_ID | sort -u | wc -l)
  if [[ $scenario == failed-signed-in ]]; then
    check "It had all three starts, and each used up one try" is "$left" "2 1 0"
    check "greenboot only restarted the two with nobody signed in" is "$by_itself" 2
  else
    # The good version writes a count too, on the start that goes back: -1 from the boot menu, 0 if Linux does the counting.
    check "The update failed on one start only" is "$failed_starts" 1
    check "It went back on the very next start (counts: $left)" grep -qxE '2 (-1|0)' <<< "$left"
    check "And greenboot never restarted it" is "$by_itself" 0
  fi
  check "Nothing is left behind" guest 'test ! -e /boot/orrery-stuck'
  exit "$failed"
fi
said=$(guest "journalctl -u orrery-boot-deadline.service --since @$since_time -o cat --no-pager -q")
starts_used=$(guest "journalctl -u orrery-boot-deadline.service --since @$since_time -o json --output-fields=_BOOT_ID --no-pager -q" | jq -r ._BOOT_ID | sort -u | wc -l)
if [[ $scenario == signed-in ]]; then
  check "It went back after two stuck starts" is "$starts_used" 2
  check "And only the one with nobody signed in was restarted" is "$(grep -c "Restarting\.$" <<< "$said")" 1
else
  check "It went back on the very next start" is "$starts_used" 1
  check "And the time limit itself never restarted it" is "$(grep -c "Restarting\.$" <<< "$said")" 0
fi
check "Nothing is left behind" guest 'test ! -e /boot/orrery-stuck'

;;
crash)
if [[ $menu_counts == yes ]]; then
  say "== 3. Linux itself crashes =="
  update crash
  undone crash "It didn't get as far as the start-up checks."
else
  # Only the boot menu can go back from this, and we don't add our own code to it.
  say "NOTE: 3. Not tested: on this machine, an update whose Linux crashes is NOT undone. Choose the old version by hand."
fi

;;
lost-count)
say "== 3. Linux crashes, and the count was never saved =="
# Explains run 51121897737, where a crash was never undone. greenboot and Orrery wrote the boot settings at the same
# moment at shutdown. First: does that lose writes? Then: does losing the count give the same endless restarts?
lost=$(guest 'f=/run/race; grub2-editenv $f create; lost=0
  for i in $(seq 300); do
    grub2-editenv $f set boot_counter=$i boot_success=0 2>/dev/null & grub2-editenv $f set fallback=$i 2>/dev/null & wait
    v=$(grub2-editenv $f list 2>/dev/null)
    grep -qx "boot_counter=$i" <<< "$v" && grep -qx "fallback=$i" <<< "$v" || lost=$((lost + 1))
  done; echo $lost')
say "NOTE: writing twice at the same moment lost a write $lost times out of 300"
check "Two writers at once do lose writes" test "${lost:-0}" -gt 0
guest 'systemctl mask orrery-update-trial.service' || die "couldn't switch the count off"
count_starts() { grep -ac 'BdsDxe: starting' "$out/serial.log" || true; }
starts=$(count_starts)
update crash
end=$((SECONDS + 1200))
while ((SECONDS < end && $(count_starts) - starts < 12)); do sleep 10; done
say "NOTE: $(($(count_starts) - starts)) starts in $((SECONDS - since)) seconds. With the count, it goes back on the fourth"
check "Without the count, it restarts forever, as in run 51121897737" test "$(($(count_starts) - starts))" -ge 12
check "And never gets back to the version that works" is "$(version)" ""
kill "$vm"; wait "$vm" || true
# Look at the boot settings on the disk itself.
sudo modprobe nbd max_part=8
sudo qemu-nbd -r -c /dev/nbd0 "$work/disk.qcow2"
sleep 3
mkdir "$work/boot"
sudo mount -o ro,noload /dev/nbd0p3 "$work/boot"
sudo cat "$work/boot/grub2/grubenv" | tr -d '#' > "$out/grubenv-on-disk.txt"
sudo umount "$work/boot"
sudo qemu-nbd -d /dev/nbd0 > /dev/null
check "The settings on the disk have greenboot's note" grep -q '^greenboot_next_deployment_id=sha256:' "$out/grubenv-on-disk.txt"
check "And no count" bash -c '! grep -q "^boot_counter=" "$1"' _ "$out/grubenv-on-disk.txt"
exit "$failed"
;;
later)
say "== 3. A newer, fixed version =="
guest 'systemctl unmask rpm-ostreed-automatic.timer rpm-ostreed-automatic.service && systemctl start rpm-ostreed-automatic.timer' || true
check "With the other updater switched back on, this test notices" is "$(updaters)" "bootc-fetch-apply-updates.timer rpm-ostreed-automatic.timer"
guest 'systemctl stop rpm-ostreed-automatic.timer; systemctl mask rpm-ostreed-automatic.timer rpm-ostreed-automatic.service' || true
offer fixed
id=$(boot_id)
check "The automatic updater still installs newer versions" guest 'systemctl start bootc-fetch-apply-updates.service'
sleep 90
check "It doesn't restart the PC by itself" is "$(boot_id)" "$id"
check "The fixed version is waiting" is "$(guest bootc status --json | jq -r .status.staged.image.imageDigest)" "$(digest fixed)"
restart || die "the fixed version didn't start"
check "The fixed version is running" is "$(version)" fixed

say "== 4. A check fails with no update behind it =="
guest 'printf "#!/usr/bin/bash\nexit 1\n" > /etc/greenboot/check/required.d/99-test.sh; chmod +x /etc/greenboot/check/required.d/99-test.sh'
starts=$(guest 'journalctl --list-boots --no-pager -q | wc -l')
id=$(boot_id)
guest systemctl reboot || true
sleep 240
settle "$id" 420 || true
id=$(boot_id)
sleep 90
check "It doesn't restart forever" is "$(boot_id)" "$id"
say "It restarted $(($(guest 'journalctl --list-boots --no-pager -q | wc -l') - starts)) times before stopping"
check "It doesn't roll back" is "$(version)" fixed
check "The sign-in screen is still there" guest 'systemctl is-active display-manager.service'
keep 7-no-update
guest 'rm /etc/greenboot/check/required.d/99-test.sh'
restart || die "it didn't start after the check was fixed"
check "After the check is fixed and it restarts, it's still the same version" is "$(version)" fixed
check "And its checks pass" guest 'systemctl is-active greenboot-healthcheck.service'
;;
*) die "unknown scenario: $scenario" ;;
esac
exit "$failed"
