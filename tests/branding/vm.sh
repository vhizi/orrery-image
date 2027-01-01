# shellcheck shell=bash
# A throwaway virtual machine at 1920x1080, for the scripts in this folder: "source vm.sh disk.raw key output-folder".
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
disk=$1 key=$2 out=$3
mkdir -p "$out"; work=$(mktemp -d); cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"
qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive file="$disk",format=raw,if=virtio -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -vga none -device "${display:-virtio-vga,xres=1920,yres=1080}" -display none -serial "file:$out/serial.log" \
  -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$(printf '[Unit]\nWants=sshd.service\n' | base64 -w0)" \
  -device qemu-xhci -device usb-tablet -audiodev "wav,id=sound,path=$out/heard.wav" -device ich9-intel-hda -device hda-output,audiodev=sound \
  -qmp "unix:$work/qmp,server,nowait" -monitor "unix:$work/monitor,server,nowait" & vm=$!
trap 'guest "journalctl -b --no-pager -o short-monotonic" > "$out/journal.txt" 2>&1; kill $vm; rm -rf "$work"' EXIT
monitor() { echo "$1" | socat - "UNIX-CONNECT:$work/monitor" > /dev/null 2>&1; }
shot() { monitor "screendump $out/$1.png -f png"; sleep 0.4; }
guest() { ssh -n -i "$key" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=3 root@127.0.0.1 "$@"; }
# Starts something in the signed-in session and leaves it running.
user() { guest "setpriv --reuid=tester --regid=tester --init-groups env HOME=/home/tester XDG_RUNTIME_DIR=/run/user/\$(id -u tester) systemd-run --user -q --collect $*"; }
greeter() { for _ in $(seq 60); do guest 'grep -qs "^CLASS=greeter" /run/systemd/sessions/*' && break; sleep 2; done; sleep 10; }
password=orrerytest
# Runs something as the signed-in user and waits for its answer.
as_user() { guest "setpriv --reuid=tester --regid=tester --init-groups env HOME=/home/tester XDG_RUNTIME_DIR=/run/user/\$(id -u tester) DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/\$(id -u tester)/bus WAYLAND_DISPLAY=wayland-0 $*"; }
point() { python3 "$here/pointer.py" "$work/qmp" "$@"; } # point x y [click]
type_in() { local i; for ((i = 0; i < ${#1}; i++)); do monitor "sendkey ${1:i:1}"; sleep 0.15; done; }
failed=0
check() { local what=$1; shift; if "$@"; then echo "ok: $what"; else echo "FAIL: $what"; failed=1; fi; }
booted() { for _ in $(seq 60); do guest true && return; sleep 3; done; return 1; }
prepare() { # an account to sign in with
  booted || { echo "FAIL: it never started"; exit 1; }
  # Let the first sign-in screen come up before restarting it for the new account.
  for _ in $(seq 60); do guest 'systemctl is-active -q graphical.target' && break; sleep 2; done; sleep 10; shot prepare-first
  guest "useradd -m tester; echo 'tester:$password' | chpasswd; touch /etc/plasma-setup-done
    rm -f /etc/plasmalogin.conf.d/99-plasma-setup.conf; systemctl restart display-manager" > "$out/prepare.txt" 2>&1
  guest 'id tester' > /dev/null || { echo "FAIL: the test account couldn't be made"; cat "$out/prepare.txt"; exit 1; }
  sleep 5; greeter; shot prepare-second
  # A black picture is a few kilobytes.
  if [ "$(stat -c %s "$out/prepare-second.png")" -lt 20000 ]; then echo "FAIL: the sign-in screen is black"; exit 1; fi
}
enter() { # signs in and waits for the desktop
  type_in "$password"; monitor "sendkey ret"
  for _ in $(seq 60); do guest 'pgrep -u tester -x plasmashell' > /dev/null && break; sleep 2; done
  sleep 15; guest 'pkill -u tester -f plasma-welcome'; sleep 1
}
switch_to() { # changes the theme without signing out
  user "plasma-apply-lookandfeel -a org.orrery.$1.desktop"; sleep 15
  as_user kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage | grep -qx "org.orrery.$1.desktop" || { echo "FAIL: the switch to $1 didn't happen"; failed=1; }
}
