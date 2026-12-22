#!/usr/bin/env bash
# The installer must refuse an Orrery that isn't signed with the key it holds. This swaps in somebody else's key, only
# in the running installer, and checks that the install fails because of the signature.
# Usage: installer/test-wrong-key.sh path/to/installer.iso output-folder
# Needs qemu, OVMF, mtools, dosfstools, socat, netpbm, openssl and /dev/kvm.
set -euo pipefail

iso=$(realpath "$1")
mkdir -p "$2"
out=$(realpath "$2")
here=$(dirname "$(realpath "$0")")
work=$(mktemp -d "${WORKDIR:-$PWD}/vmtest.XXXXXX")
trap 'kill "${vm:-}" 2>/dev/null || true; rm -rf "$work"' EXIT

wrong=$(openssl ecparam -name prime256v1 -genkey -noout | openssl ec -pubout 2>/dev/null | base64 -w0)
{
  cat "$here/test.ks"
  cat <<KS
%pre --erroronfail
echo $wrong | base64 -d > /etc/pki/containers/orrery.pub
%end
%pre
# When the install fails, the installer shows an error and waits for a click. Nobody is there, so this notices the
# failure, saves the logs and turns the machine off.
cat > /tmp/watch-for-failure <<'WATCH'
until grep -qs "bootc installation failed" /tmp/anaconda.log /tmp/syslog || journalctl -b --no-pager | grep -q "bootc installation failed"; do sleep 5; done
sleep 5
mkdir -p /tmp/answers
mount LABEL=OEMDRV /tmp/answers
journalctl -b --no-pager > /tmp/answers/journal.log
cp /tmp/anaconda.log /tmp/program.log /tmp/answers/
echo reached > /tmp/answers/failed
umount /tmp/answers
poweroff -f
WATCH
setsid bash /tmp/watch-for-failure > /dev/null 2>&1 < /dev/null &
%end
KS
} > "$work/ks.cfg"
truncate -s 64M "$work/answers.img"
mkfs.vfat -n OEMDRV "$work/answers.img" >/dev/null
mcopy -i "$work/answers.img" "$work/ks.cfg" ::ks.cfg
qemu-img create -q -f qcow2 "$work/disk.qcow2" 80G
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"

qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive file="$work/disk.qcow2",if=virtio,discard=unmap \
  -drive file="$work/answers.img",if=virtio,format=raw \
  -cdrom "$iso" -no-reboot -nic user,model=virtio-net-pci -device virtio-rng-pci -vga std -display none \
  -serial "file:$out/serial.log" -monitor "unix:$work/monitor,server,nowait" &
vm=$!
for ((minute = 1; minute <= 12; minute++)); do
  for _ in $(seq 12); do sleep 5; kill -0 "$vm" 2>/dev/null || break 2; done
  echo "screendump $work/shot.ppm" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null 2>&1 || true
  sleep 1
  pnmtopng "$work/shot.ppm" > "$out/wrong-key-$minute.png" 2>/dev/null || true
done
if kill -0 "$vm" 2>/dev/null; then echo "FAIL: the installer was still going after 12 minutes"; exit 1; fi

mcopy -n -i "$work/answers.img" ::anaconda.log ::program.log ::journal.log "$out/" || true
if ! mdir -i "$work/answers.img" ::failed >/dev/null 2>&1; then
  echo "FAIL: the install didn't report an error, so a wrong key may have been accepted"
  exit 1
fi
if ! grep -hiE 'signature verification failed|signature was required' "$out/anaconda.log" "$out/program.log" "$out/journal.log" | tail -3 | cut -c1-400 | grep .; then
  echo "FAIL: the install failed, but not because of the signature"
  tail -20 "$out/program.log"
  exit 1
fi
echo "PASS: a wrong key stops the install"
