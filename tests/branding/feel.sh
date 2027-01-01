#!/usr/bin/env bash
# Cursors and sounds on a throwaway virtual machine, in Calm companion and then in Riso print without signing out.
# Usage: tests/branding/feel.sh disk.raw key output-folder
set -uo pipefail
# The usual virtual screen draws the pointer by itself, where a photo can't see it. This one can't, so KDE has to.
display=VGA,edid=on,xres=1920,yres=1080,vgamem_mb=64
source "$(dirname "$0")/vm.sh" "$@"
theirs=$(cd "$here/../../branding/kde" && pwd)
names=(left_ptr pointer text wait progress move ns-resize ew-resize nesw-resize nwse-resize not-allowed)

at() { # at name cursor-theme cursor size x y : is that cursor there, with its click point on the pointer?
  local said
  point "$5" "$6"; sleep 0.6; shot "$1"
  said=$(python3 "$here/cursor-check.py" "$out/bare.png" "$out/$1.png" "$theirs/cursors/$2/cursors/$3" "$4" "$5" "$6")
  local ok=$?; echo "   $1: $said"; return "$ok"
}
bare() { point 1919 1079; sleep 0.8; shot bare; }
cursors() { # cursors theme cursor-theme size
  local i x
  user env QT_FORCE_STDERR_LOGGING=1 qml-qt6 /usr/share/orrery-test/cursors.qml; sleep 5; bare
  for i in "${!names[@]}"; do
    x=$((160 * i + 80)); check "$1 at $3 px: ${names[i]}" at "$1-$3-${names[i]}" "$2" "${names[i]}" "$3" "$x" 500
  done
  if [[ $3 == 24 ]]; then
    for i in 3 4; do # the two that turn. Uneven waits, so they can't keep meeting the same picture
      for wait in 0.13 0.31 0.07 0.22 0.17 0.41 0.1 0.27; do sleep $wait; at "$1-turning" "$2" "${names[i]}" 24 $((160 * i + 80)) 500; done | grep -o 'frame [0-9]*' | sort -u > "$work/frames"
      check "$1: ${names[i]} turns ($(paste -sd, "$work/frames"))" [ "$(wc -l < "$work/frames")" -ge 3 ]
    done
    point 80 700 click; point 240 333 click; sleep 1
    guest 'journalctl -b --no-pager -o cat | grep "clicked" | tail -2' | tee "$work/clicks"
    check "$1: clicks land where the pointer is" [ "$(grep -cE 'clicked 0 80(\.[0-9]+)? 700|clicked 1 240(\.[0-9]+)? 333' "$work/clicks")" = 2 ]
  fi
  guest 'pkill -u tester -f cursors.qml'; sleep 1
}
edges() { # edges theme cursor-theme : a real window's edges and corners
  user dolphin; sleep 8
  guest "echo $(base64 -w0 <<< 'for (const w of workspace.windowList()) if (String(w.resourceClass).includes("dolphin")) w.frameGeometry = {x: 600, y: 200, width: 800, height: 600};') | base64 -d > /tmp/orrery-place.js; chmod 644 /tmp/orrery-place.js"
  as_user busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting loadScript ss /tmp/orrery-place.js "place-$1" > /dev/null
  as_user busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting start > /dev/null; sleep 2; bare
  check "$1: left edge" at "$1-edge-left" "$2" ew-resize 24 598 500
  check "$1: right edge" at "$1-edge-right" "$2" ew-resize 24 1402 500
  check "$1: bottom edge" at "$1-edge-bottom" "$2" ns-resize 24 1000 802
  check "$1: bottom right corner" at "$1-corner-br" "$2" nwse-resize 24 1402 802
  check "$1: bottom left corner" at "$1-corner-bl" "$2" nesw-resize 24 598 802
  guest 'pkill -u tester dolphin'
}
now() { echo $(( ($(stat -c %s "$out/heard.wav") - 44) / 4 )); }
heard() { # heard label set sound command... : runs the command and checks what came out of the speakers
  local label=$1 set=$2 sound=$3 from; shift 3
  from=$(now); "$@" > /dev/null; sleep 5
  echo "   $label: $(python3 "$here/sound-check.py" "$out/heard.wav" "$(bc <<< "scale=2; $from/44100")" "$(bc <<< "scale=2; $(now)/44100")" "$theirs/sounds" "$set" "$sound" 2>&1)" | tee "$work/said"
  check "$label" grep -q "heard $set / $sound " "$work/said"
}
sounds() { # sounds theme set
  heard "$1: a notification" "$2" message-new-instant as_user notify-send -h string:sound-name:message-new-instant Hello
  heard "$1: a warning" "$2" dialog-warning user kdialog --sorry Careful; guest 'pkill -u tester kdialog'
  # KDE only plays these for ports that say they're removable, which virtual ones never do. So its own events are sent
  # directly here, and a real USB drive is a check for the gaming PC.
  heard "$1: a device plugged in" "$2" device-added user qml-qt6 /usr/share/orrery-test/event.qml -- deviceAdded
  heard "$1: a device pulled out" "$2" device-removed user qml-qt6 /usr/share/orrery-test/event.qml -- deviceRemoved
}

booted
prepare; enter
# On a Bazzite base Steam opens by itself, and its windows would land in the photos
guest 'pkill -u tester -f steam; sleep 3; pkill -KILL -u tester -f steam'
guest 'grep -A3 -E "^\[Event/(messageWarning|deviceAdded|deviceRemoved|notification)\]" /usr/share/knotifications6/plasma_workspace.notifyrc' > "$out/events.txt"
# Something has to keep the sound output running, or its first moments are lost and the recording has gaps.
user pacat --playback /dev/zero; sleep 2; as_user wpctl status | sed -n '/Sinks/,/Sources/p'

all() { # all theme cursor-theme set
  sounds "$1" "$3"; cursors "$1" "$2" 24; edges "$1" "$2"
}
all calm OrreryCalmCompanion orrery-soft-pads
switch_to riso
echo "--- Riso print, without signing out ---"
from=$(now); as_user notify-send -h string:sound-name:message-new-instant Hello; sleep 5
echo "note: after the switch KDE plays: $(python3 "$here/sound-check.py" "$out/heard.wav" "$(bc <<< "scale=2; $from/44100")" "$(bc <<< "scale=2; $(now)/44100")" "$theirs/sounds" orrery-paper-and-print message-new-instant 2>&1)"
# KDE doesn't change the sound set with the theme. Task 09 will, this way.
as_user kwriteconfig6 --notify --file kdeglobals --group Sounds --key Theme orrery-paper-and-print; sleep 2
all riso OrreryRisoPrint orrery-paper-and-print
as_user kwriteconfig6 --file kcminputrc --group Mouse --key cursorSize 48
as_user busctl --user emit /KGlobalSettings org.kde.KGlobalSettings notifyChange ii 5 0; sleep 3
cursors riso OrreryRisoPrint 48
exit "$failed"
