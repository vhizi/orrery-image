#!/usr/bin/env bash
# Someone who installed Orrery before its branding, and whose updates came from the old updater (rpm-ostree's). Do they get the
# start-up screen, compression and Orrery's lock screen, and keep their own choices?
# FROM=bazzite: they started on the Bazzite-based Orrery and switched by hand, as Harvey did, so their account has its pins.
# The disk has the older image on it, and the update is at 10.0.2.2:5000/orrery:offered.
# Usage: tests/old-install.sh disk.raw key output-folder
set -uo pipefail
source "$(dirname "$0")/branding/vm.sh" "$@"
is_locked() { as_user busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive | grep -q true; }
is_open() { for _ in $(seq 10); do is_locked || return 0; sleep 1; done; return 1; }
boot_id() { guest cat /proc/sys/kernel/random/boot_id 2>/dev/null; }
restart() { # restart name: photographs the whole start
  local old n=0 now end=$((SECONDS + 420)); old=$(boot_id); guest systemctl reboot
  mkdir -p "$out/$1"
  while ((SECONDS < end)); do
    shot "$1/$(printf %03d $n)"; n=$((n + 1)); sleep 0.4
    if ((n % 5 == 0)); then now=$(boot_id); [[ -n $now && $now != "$old" ]] && break; fi
  done
  for _ in $(seq 60); do guest 'case $(systemctl is-system-running) in running | degraded) ;; *) false ;; esac' && break; sleep 2; done
  greeter
}
lock_up() { # the way Harvey did it, with a picture every half second
  shot "$1-00"; monitor 'sendkey meta_l-l'; for n in $(seq -w 1 40); do monitor "screendump $out/$1-$n.png -f png"; sleep 0.1; done; sleep 2
  check "$1: Super+L locks it" is_locked
  type_in "$password"; sleep 1; shot "$1-asking"; monitor 'sendkey ret'; check "$1: the password opens it" is_open; sleep 2
}
tell() { # everything that could decide which lock screen and which pins
  guest "echo '## start'; cat /proc/cmdline /usr/share/orrery-test; findmnt -l -t btrfs -no TARGET,OPTIONS; rpm-ostree status; cat /boot/loader/entries/*.conf; ls -la /boot/loader/entries/
    echo '## options'; journalctl -b -u orrery-start-options -o cat --no-pager
    echo '## user files'; cd /home/tester/.config; ls -la . kdedefaults; grep -rn . kdeglobals kdedefaults kscreenlockerrc plasmashellrc plasma-org.kde.plasma.desktop-appletsrc
    echo '## kwin'; tr '\0' '\n' < /proc/\$(pgrep -u tester -x kwin_wayland | head -1)/environ | grep -iE 'plasma|xdg|qt'
    echo '## unit'; setpriv --reuid=tester --regid=tester --init-groups env XDG_RUNTIME_DIR=/run/user/\$(id -u tester) systemctl --user cat plasma-kwin_wayland.service
    echo '## defaults'; grep -rn . /usr/share/kde-settings/kde-profile/default/xdg/kscreenlockerrc /etc/xdg/kscreenlockerrc; ls /usr/share/plasma/shells /usr/share/applications /var/lib/flatpak/exports/share/applications
    echo '## browser'; setpriv --reuid=tester --regid=tester --init-groups env HOME=/home/tester xdg-settings get default-web-browser; cat /usr/share/applications/*mimeapps.list /etc/xdg/mimeapps.list
    echo '## locker'; journalctl -b --no-pager -o short-monotonic | grep -iE 'kscreenlocker|lockscreen|greet'" > "$out/$1.txt" 2>&1
}
options() { guest 'cat /proc/cmdline' | tr ' ' '\n' | grep -cxE 'rhgb|quiet|panic=30'; }
only_ours() { python3 "$here/../old-install/seen-behind.py" "$out/$1-00.png" "$out/$1-40.png" "$out/$1"-??.png; }
pins() { guest 'grep -h ^launchers= /home/tester/.config/plasma-org.kde.plasma.desktop-appletsrc'; }
splash() { guest 'journalctl -b -o cat --no-pager | grep -q "Started.*Show Plymouth Boot Screen" && grep -qw rhgb /proc/cmdline'; }

# 1. The older version, in everyday use
prepare; enter; shot 1-desktop
as_user kwriteconfig6 --file kscreenlockerrc --group Daemon --key Timeout 17
lock_up 1-lock
# Their own app, pinned by hand, next to what's pinned already. And one that isn't there.
guest 'printf "[Desktop Entry]\nType=Application\nName=My own\nExec=true\nIcon=face-smile\n" > /usr/local/my-own; install -D -o tester -g tester /usr/local/my-own /home/tester/.local/share/applications/my-own.desktop; chown -R tester: /home/tester/.local'
pin_script='for (const p of panels()) for (const w of p.widgets("org.kde.plasma.icontasks")) { w.currentConfigGroup = ["General"]; w.writeConfig("launchers", String(w.readConfig("launchers")).split(",").concat(["applications:my-own.desktop", "applications:not-there.desktop"])); }'
ssh -i "$key" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR root@127.0.0.1 'cat > /var/tmp/pin.js; chmod 644 /var/tmp/pin.js' <<< "$pin_script"
as_user 'bash -c "busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s \"\$(cat /var/tmp/pin.js)\""'; sleep 3
shot 1-desktop-pins; echo "note: pinned before: $(pins)"; tell 1-before
check "the older version has no branding" guest '! test -e /usr/share/plasma/shells/org.orrery.lockscreen'

# 2. Its own updater fetches the new one
guest 'mkdir -p /etc/containers/registries.conf.d; printf "[[registry]]\nlocation = \"10.0.2.2:5000\"\ninsecure = true\n" > /etc/containers/registries.conf.d/99-test.conf
  if [ "'"${FROM:-bespoke}"'" = bazzite ]; then bootc switch 10.0.2.2:5000/orrery:offered; else systemctl start rpm-ostreed-automatic.service; fi
  for _ in $(seq 180); do [ -e /run/ostree/staged-deployment ] && break; sleep 5; done; journalctl -u rpm-ostreed-automatic --no-pager -o cat | tail -20; rpm-ostree status' > "$out/2-update.txt" 2>&1
check "the old updater has it waiting" guest 'test -e /run/ostree/staged-deployment'
guest 'test -e /run/ostree/staged-deployment' || exit 1 # nothing after this would mean anything
restart 2-first-start
check "the new version started" guest "grep -qx '${WANT:?}' /usr/share/orrery-test"
echo "note: on the first start it has $(options) of the 3 start-up options"
shot 2-sign-in; enter; shot 2-desktop
lock_up 2-lock; tell 2-after
echo "note: pinned after: $(pins)"
check "pins to apps that aren't there are gone" bash -c '! grep -qE "not-there|lutris" <<< "$1"' - "$(pins)"
icon=$(guest 'sed -n "/^plugin=org.kde.plasma.kickoff/,/^plugin=/s/^icon=//p" /home/tester/.config/plasma-org.kde.plasma.desktop-appletsrc')
echo "note: the start button's icon: ${icon:-the default}"
check "the start button's icon exists" guest "find /usr/share/icons -name '${icon:-start-here-kde-symbolic}.*' | grep -q ."
check "and their own pin stays" grep -q 'my-own.desktop' <<< "$(pins)"
check "with System Settings or the file manager" grep -qE 'systemsettings|filemanager|dolphin' <<< "$(pins)"
check "KDE's own picture never shows behind the lock screen" only_ours 2-lock

# 3. The start after that
restart 3-second-start; enter; shot 3-desktop; lock_up 3-lock; tell 3-after
check "it has all 3 start-up options" [ "$(options)" = 3 ]
check "the start-up screen is used" splash
check "each option is there once" guest '! tr " " "\n" < /proc/cmdline | grep -xE "rhgb|quiet|panic=30" | sort | uniq -d | grep .'
check "the start-up checks pass" guest 'systemctl is-active -q greenboot-healthcheck.service'
if [ "$WANT" = fixed ]; then check "there's one automatic updater, bootc's" [ "$(guest "$(cat "$here/../updaters.sh")")" = bootc-fetch-apply-updates.timer ]; fi
check "compression is on" guest 'findmnt -no OPTIONS --target /var | grep -q compress='
check "there are still two versions in the boot menu" [ "$(guest 'ls /boot/loader/entries/*.conf | wc -l')" = 2 ]
check "the lock screen is Orrery's" guest 'tr "\0" "\n" < /proc/$(pgrep -u tester -x kwin_wayland | head -1)/environ | grep -qx PLASMA_DEFAULT_SHELL=org.orrery.lockscreen'
check "the lock screen had no faults" guest '! journalctl -b --no-pager -o cat | grep -i "kscreenlocker_greet" | grep -iE "error|crash|failed|falling back"'
check "nor on the next start" only_ours 3-lock
check "their own lock setting is kept" [ "$(as_user kreadconfig6 --file kscreenlockerrc --group Daemon --key Timeout)" = 17 ]

# 4. Taking one out again is a choice, and it stays out
if [ "$WANT" = fixed ]; then
  guest 'rpm-ostree kargs --delete=quiet' > "$out/4-take-out.txt" 2>&1; restart 4-without-quiet
  check "an option someone takes out stays out" guest '! grep -qw quiet /proc/cmdline && grep -qw rhgb /proc/cmdline'
  restart 5-again; check "and on the start after" guest '! grep -qw quiet /proc/cmdline'
fi
exit "$failed"
