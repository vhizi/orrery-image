#!/usr/bin/env bash
# Starts a disk in a throwaway virtual machine at 1920x1080 and photographs the start-up screen the whole way.
# Usage: tests/branding/splash.sh disk.raw key output-folder [disk-password]
set -uo pipefail
disk=$1 key=$2 out=$3 password=${4:-}
mkdir -p "$out"; work=$(mktemp -d); cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"
qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive file="$disk",format=raw,if=virtio -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -vga none -device virtio-vga,xres=1920,yres=1080 -display none -serial "file:$out/serial.log" \
  -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$(printf '[Unit]\nWants=sshd.service\n' | base64 -w0)" \
  -monitor "unix:$work/monitor,server,nowait" & vm=$!
trap 'kill $vm; rm -rf "$work"' EXIT
sleep 1
monitor() { echo "$1" | socat - "UNIX-CONNECT:$work/monitor" > /dev/null 2>&1; }
guest() { ssh -n -i "$key" -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=3 root@127.0.0.1 "$@"; }
typed=0
for n in $(seq -w 1 240); do
  monitor "screendump $out/$n.png -f png"; sleep 0.5
  # Half the letters, a wrong password, then the right one, so the dots and a second prompt can be seen.
  if [[ -n $password && $typed == 0 && $((10#$n)) == 60 ]]; then
    for c in w r o n g; do monitor "sendkey $c"; sleep 0.2; done; monitor "screendump $out/$n-dots.png -f png"; sleep 1; monitor "sendkey ret"; typed=1
  elif [[ -n $password && $typed == 1 && $((10#$n)) == 90 ]]; then
    monitor "screendump $out/$n-after-wrong.png -f png"; sleep 0.3
    for ((i = 0; i < ${#password}; i++)); do
      monitor "sendkey ${password:i:1}"; sleep 0.3
      [[ $i == 0 ]] && { monitor "screendump $out/$n-first-dot.png -f png"; sleep 0.3; }
    done
    monitor "screendump $out/$n-dots.png -f png"; sleep 1; monitor "sendkey ret"; typed=2
  fi
done
for _ in $(seq 30); do guest true && break; sleep 5; done
guest 'cat /proc/cmdline; plymouth-set-default-theme; systemctl is-active display-manager; systemctl --failed --no-legend --plain
  journalctl -b --no-pager -o short-monotonic | grep -iE "plymouth|crypt|orrery-test"' > "$out/system.txt" 2>&1
cat "$out/system.txt" | head -30
