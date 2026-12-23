#!/usr/bin/env bash
# Signs a new user in on a throwaway virtual machine at 1920x1080 and photographs KDE: splash, desktop, Dolphin and System
# Settings. First as a new user gets it, then after choosing a light theme and signing in again.
# Usage: tests/branding/session.sh disk.raw key output-folder
set -uo pipefail
disk=$1 key=$2 out=$3
mkdir -p "$out"; work=$(mktemp -d); cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"
qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive file="$disk",format=raw,if=virtio -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -vga none -device virtio-vga,xres=1920,yres=1080 -display none -serial "file:$out/serial.log" \
  -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$(printf '[Unit]\nWants=sshd.service\n' | base64 -w0)" \
  -monitor "unix:$work/monitor,server,nowait" & vm=$!
trap 'kill $vm; rm -rf "$work"' EXIT
monitor() { echo "$1" | socat - "UNIX-CONNECT:$work/monitor" > /dev/null 2>&1; }
shot() { monitor "screendump $out/$1.png -f png"; sleep 0.4; }
guest() { ssh -n -i "$key" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=3 root@127.0.0.1 "$@"; }
user() { guest "setpriv --reuid=tester --regid=tester --init-groups env HOME=/home/tester XDG_RUNTIME_DIR=/run/user/\$(id -u tester) systemd-run --user -q --collect $*"; }
greeter() { for _ in $(seq 60); do guest 'grep -qs "^CLASS=greeter" /run/systemd/sessions/*' && break; sleep 2; done; sleep 10; }
password=orrerytest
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
  guest 'cat /home/tester/.config/kdedefaults/package; echo; tail -n +1 /home/tester/.config/kdedefaults/{ksplashrc,kdeglobals,plasmarc,kwinrc,kcminputrc}
    echo "### running"; systemctl --user -M tester@ list-units --no-legend --plain "app-*" | cut -c1-120
    echo "### complaints"; journalctl -b --no-pager -o cat _UID=$(id -u tester) | grep -iE "orrery|ksplash|qml.*(error|warn)|could not|failed|cannot|not found|invalid" | sort | uniq -c | sort -rn | head -60' > "$out/$1.txt" 2>&1
}
for _ in $(seq 60); do guest true && break; sleep 3; done
guest "useradd -m tester; echo 'tester:$password' | chpasswd; touch /etc/plasma-setup-done
  rm -f /etc/plasmalogin.conf.d/99-plasma-setup.conf; systemctl restart display-manager" > "$out/prepare.txt" 2>&1
greeter
sign_in calm
user plasma-apply-lookandfeel -a org.orrery.riso.desktop; sleep 15; shot riso-switched
guest 'loginctl terminate-user tester'; sleep 5
greeter
sign_in riso
tail -n +1 "$out"/calm.txt "$out"/riso.txt
for t in calm riso; do grep -qx "org.orrery.$t.desktop" "$out/$t.txt" || { echo "FAIL: KDE isn't using $t"; failed=1; }; done
exit "${failed:-0}"
