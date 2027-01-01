#!/usr/bin/env bash
# Signs a new user in on a throwaway virtual machine at 1920x1080 and photographs KDE: splash, desktop, Dolphin and System
# Settings. First as a new user gets it, then after choosing a light theme and signing in again.
# Usage: tests/branding/session.sh disk.raw key output-folder
set -uo pipefail
source "$(dirname "$0")/vm.sh" "$@"
sign_in() { # sign_in name
  local i n
  shot "$1-0-sign-in"
  for ((i = 0; i < ${#password}; i++)); do monitor "sendkey ${password:i:1}"; sleep 0.2; done
  monitor "sendkey ret"
  for n in $(seq -w 1 40); do shot "$1-1-splash-$n"; done
  for _ in $(seq 30); do guest 'pgrep -u tester -x plasmashell' > /dev/null && break; sleep 2; done
  sleep 15
  shot "$1-2-first-look"
  guest 'pkill -u tester -f plasma-welcome' # KDE's own welcome window, if there is one
  sleep 2; shot "$1-3-desktop"
  user dolphin; sleep 8; shot "$1-4-dolphin"
  user systemsettings; sleep 10; shot "$1-5-settings"
  user kcmshell6 kcm_about-distro; sleep 8; shot "$1-6-about"; guest 'pkill -u tester kcmshell6'
  user konsole; sleep 6; shot "$1-7-konsole"; guest 'pkill -u tester konsole'
  guest 'cat /home/tester/.config/kdedefaults/package; echo; tail -n +1 /home/tester/.config/kdedefaults/{ksplashrc,kdeglobals,plasmarc,kwinrc,kcminputrc}
    echo "### running"; systemctl --user -M tester@ list-units --no-legend --plain "app-*" | cut -c1-120
    echo "### complaints"; journalctl -b --no-pager -o cat _UID=$(id -u tester) | grep -iE "orrery|ksplash|qml.*(error|warn)|could not|failed|cannot|not found|invalid" | sort | uniq -c | sort -rn | head -60' > "$out/$1.txt" 2>&1
}
prepare
sign_in calm
banner() { as_user "bash -lic true" 2> /dev/null; }
check "a new terminal shows Orrery's banner" [ "$(banner | grep -c '^  Orrery 45\.')" = 1 ]
check "and no other one" [ "$(banner | grep -ciE 'bazzite|ujust|universal blue')" = 0 ]
as_user orrery-motd off; check "orrery-motd off hides it" [ -z "$(banner)" ]
as_user orrery-motd on; check "orrery-motd on brings it back" [ -n "$(banner)" ]
# On a Bazzite base: its Portal and announcements don't open at sign-in, and Steam still does.
opened() { as_user systemctl --user show -p LoadState,ActiveEnterTimestamp "$1" | tr '\n' ' '; }
if guest 'grep -rqs bazzite /etc/xdg/autostart'; then
  for app in portal announcement; do
    unit="'app-bazzite\\x2d$app@autostart.service'"; echo "   $app: $(opened "$unit")"
    check "Bazzite's $app doesn't open" grep -q 'LoadState=masked' <(opened "$unit")
  done
fi
switch_to riso; shot riso-switched
guest 'loginctl terminate-user tester'; sleep 5
greeter
sign_in riso
tail -n +1 "$out"/calm.txt "$out"/riso.txt
for t in calm riso; do grep -qx "org.orrery.$t.desktop" "$out/$t.txt" || { echo "FAIL: KDE isn't using $t"; failed=1; }; done
exit "$failed"
