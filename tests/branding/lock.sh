#!/usr/bin/env bash
# The lock screen on a throwaway virtual machine: lock, wrong password, Caps Lock, right password, switch user, and nothing
# about a running game. In Calm companion, then in Riso print without signing out.
# Usage: tests/branding/lock.sh disk.raw key output-folder
set -uo pipefail
source "$(dirname "$0")/vm.sh" "$@"
game='Secret Game Title'

is_locked() { as_user busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive | grep -q true; }
is_open() { for _ in $(seq 10); do is_locked || return 0; sleep 1; done; return 1; }
still_locked() { sleep 2; is_locked; }
lock() {
  guest 'loginctl lock-sessions'
  for _ in $(seq 20); do is_locked && break; sleep 0.5; done
  sleep 4
}
ours() { # KWin was told to use ours, and the screen locker had nothing to complain about
  guest "tr '\0' '\n' < /proc/\$(pgrep -u tester -x kwin_wayland | head -1)/environ | grep -qx PLASMA_DEFAULT_SHELL=org.orrery.lockscreen" &&
    ! guest 'journalctl -b --no-pager -o cat' | grep -i 'org.orrery.lockscreen' | grep -iE 'error|not (a type|installed|defined)|cannot|unavailable|binding loop|failed' 
}
try() { # try theme
  shot "$1-0-desktop"
  lock; check "$1: it locks" is_locked
  shot "$1-1-idle"
  # Something that arrives while it's locked mustn't show either.
  as_user notify-send -a Steam "'$game'" "'$game is running'"; sleep 1; shot "$1-2-idle-with-a-notification"
  monitor 'sendkey spc'; sleep 2; shot "$1-3-asking"
  type_in wrong; sleep 0.5; shot "$1-4-typed"
  monitor 'sendkey ret'
  for n in 1 2 3; do sleep 1; shot "$1-5-wrong-$n"; done
  check "$1: a wrong password doesn't open it" still_locked
  sleep 3; monitor 'sendkey caps_lock'; sleep 1; shot "$1-6-caps-lock"; monitor 'sendkey caps_lock'; sleep 1
  type_in "$password"; monitor 'sendkey ret'
  check "$1: the right password opens it" is_open
  sleep 2; shot "$1-7-open-again"
  # Typing the password straight away has to work too: the first key both wakes it and counts.
  lock; type_in "$password"; monitor 'sendkey ret'
  check "$1: the password works without waking it first" is_open
  check "$1: it's Orrery's lock screen, without errors" ours
}

prepare; enter
# A stand-in for a game: a full-screen window and a media player, both with the game's name.
ssh -i "$key" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR root@127.0.0.1 'cat > /usr/local/bin/pretend-player; chmod 755 /usr/local/bin/pretend-player' <<PLAYER
#!/usr/bin/python3
from gi.repository import Gio, GLib
xml = '<node>' + ''.join(f'<interface name="org.mpris.MediaPlayer2{i}">' + ''.join(f'<property name="{n}" type="{t}" access="read"/>' for n, t in p) + '</interface>' for i, p in (
    ('', (('Identity', 's'), ('CanQuit', 'b'), ('CanRaise', 'b'), ('HasTrackList', 'b'))),
    ('.Player', (('PlaybackStatus', 's'), ('Metadata', 'a{sv}'), ('CanControl', 'b'), ('CanPlay', 'b'), ('CanPause', 'b'), ('CanGoNext', 'b'), ('CanGoPrevious', 'b'))))) + '</node>'
values = {'Identity': GLib.Variant('s', '$game'), 'PlaybackStatus': GLib.Variant('s', 'Playing'),
          'Metadata': GLib.Variant('a{sv}', {'xesam:title': GLib.Variant('s', '$game'), 'mpris:trackid': GLib.Variant('o', '/game')})}
def got(bus, name):
    for i in Gio.DBusNodeInfo.new_for_xml(xml).interfaces:
        bus.register_object('/org/mpris/MediaPlayer2', i, None, lambda c, s, p, i, n: values.get(n, GLib.Variant('b', n in ('CanControl', 'CanPlay', 'CanPause'))), None)
Gio.bus_own_name(Gio.BusType.SESSION, 'org.mpris.MediaPlayer2.game', 0, got, None, None)
GLib.MainLoop().run()
PLAYER
user pretend-player
user kdialog --title "'$game'" --msgbox "'$game'"; sleep 4
as_user busctl --user get-property org.mpris.MediaPlayer2.game /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player PlaybackStatus

try calm
# Switch user, by clicking it, then coming back.
lock; monitor 'sendkey spc'; sleep 2; point 884 1024; sleep 1; shot calm-8-pointing-at-switch-user
point 884 1024 click; sleep 8; shot calm-9-switched
check "Switch user shows the sign-in screen" guest 'grep -qs "^CLASS=greeter" /run/systemd/sessions/*'
type_in "$password"; monitor 'sendkey ret'; sleep 12; shot calm-10-back
check "signing in there comes back to the same session" [ "$(guest 'pgrep -c -u tester -x plasmashell')" = 1 ]
is_locked && { echo "note: it's still locked after coming back"; monitor 'sendkey spc'; sleep 1; type_in "$password"; monitor 'sendkey ret'; sleep 3; }

# What it costs while it's locked and nobody's there.
lock; sleep 5
guest 'p=$(pgrep -u tester -f kscreenlocker_greet | head -1); a=$(awk "{print \$14+\$15}" /proc/$p/stat); sleep 20; b=$(awk "{print \$14+\$15}" /proc/$p/stat)
  echo "measured: locked, it used $(( (b-a)*100/(20*$(getconf CLK_TCK)) ))% of one core over 20 seconds, and $(awk "/VmRSS/{print int(\$2/1024)}" /proc/$p/status) MB"'
type_in "$password"; monitor 'sendkey ret'; sleep 3
# The same for Orrery's and Breeze's as ordinary windows, with how often each redraws.
for shell in org.orrery.lockscreen org.kde.plasma.desktop; do
  user "env QT_LOGGING_RULES=qt.scenegraph.time.renderloop=true PLASMA_DEFAULT_SHELL=$shell /usr/libexec/kscreenlocker_greet --testing --shell $shell"; sleep 10
  guest 'p=$(pgrep -u tester -f "kscreenlocker_greet --testing" | head -1); a=$(awk "{print \$14+\$15}" /proc/$p/stat); t=$(date +%s); sleep 20; b=$(awk "{print \$14+\$15}" /proc/$p/stat)
    echo "measured: '$shell' used $(( (b-a)*100/(20*$(getconf CLK_TCK)) ))% of one core over 20 seconds, $(awk "/VmRSS/{print int(\$2/1024)}" /proc/$p/status) MB, and redrew $(journalctl --since @$t --no-pager -o cat _PID=$p | grep -ci "frame rendered\|syncAndRender\|Frame prepared") times"
    top -H -b -n 1 -d 5 -p $p | sed -n "7,14p"; kill $p'; sleep 2
done

switch_to riso
try riso

# A picture they picked themselves wins over the theme's. Theirs here is plain green, which no theme is.
guest 'python3 - <<"P"
import struct, zlib
def part(kind, data): return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
row = b"\0" + b"\x10\xe0\x30" * 640
open("/home/tester/my picture.png", "wb").write(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", 640, 360, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(row * 360)) + part(b"IEND", b""))
P
chown tester: "/home/tester/my picture.png"'
lock_config() { as_user kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "$@"; }
green() { python3 -c "from PIL import Image; import sys
r, g, b = Image.open(sys.argv[1]).convert('RGB').resize((64, 36), Image.BOX).getpixel((6, 28))
print('   the corner is', r, g, b); sys.exit(not (g > 40 and g > 1.3 * r and g > 1.3 * b))" "$out/$1.png"; }
theirs_or_ours() { # name theirs|ours what
  lock; shot "picture-$1"; monitor 'sendkey spc'; sleep 2; shot "picture-$1-asking"
  if [ "$2" = theirs ]; then check "$3" green "picture-$1"; check "$3, while asking for the password" green "picture-$1-asking"
  else check "$3" eval "! green picture-$1"; fi
  type_in "$password"; monitor 'sendkey ret'; check "picture $1: the password opens it" is_open; sleep 1
}
theirs_or_ours none ours "without a picture of their own, it's the theme's"
lock_config "'file:///home/tester/my picture.png'"; theirs_or_ours picked theirs "a picture they picked wins"
switch_to calm; theirs_or_ours other-theme theirs "and still does after changing the theme"
lock_config --delete "''"; theirs_or_ours cleared ours "clearing it brings the theme's back"
# Old defaults that got saved in an account, pointing at a green picture so they'd show if they counted.
guest 'for d in wallpapers backgrounds; do cp -r /usr/share/$d /var/tmp/$d; cp "/home/tester/my picture.png" /var/tmp/$d/convergence.png; mount --bind /var/tmp/$d /usr/share/$d; done
  mkdir -p /var/tmp/wallpapers/Fedora; rm -rf /var/tmp/wallpapers/Fedora/*; mkdir -p /var/tmp/wallpapers/Fedora/contents/images; cp "/home/tester/my picture.png" /var/tmp/wallpapers/Fedora/contents/images/640x360.png
  echo "{\"KPackageStructure\":\"Wallpaper/Images\",\"KPlugin\":{\"Id\":\"Fedora\",\"Name\":\"Fedora\"}}" > /var/tmp/wallpapers/Fedora/metadata.json; chmod -R a+rX /var/tmp/wallpapers /var/tmp/backgrounds'
lock_config file:///usr/share/wallpapers/convergence.png; theirs_or_ours bazzite ours "Bazzite's old default doesn't count as picked"
lock_config file:///usr/share/wallpapers/Fedora/; theirs_or_ours fedora ours "nor does Fedora's"
lock_config file:///home/tester/gone.png; theirs_or_ours gone ours "nor a picture that isn't there any more"
# The same green file under a name that is a real choice, to show the test would have seen it.
guest 'cp "/home/tester/my picture.png" /var/tmp/wallpapers/a-real-choice.png; chmod a+r /var/tmp/wallpapers/*.png'
lock_config file:///usr/share/wallpapers/a-real-choice.png; theirs_or_ours system theirs "one picked from the system's own pictures does"
as_user kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.color
as_user kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.color --group General --key Color 16,224,48
theirs_or_ours colour theirs "so does a plain colour"
guest 'journalctl -b --no-pager -o cat | grep -iE "kscreenlocker|lockscreen" | sort | uniq -c | sort -rn | head -40' | tee "$out/log.txt"
exit "$failed"
