#!/usr/bin/env bash
# Installs Orrery from the installer in a throwaway virtual machine, then starts the result.
# Usage: installer/test.sh path/to/installer.iso output-folder
# Needs qemu, OVMF, mtools, dosfstools, socat, netpbm and /dev/kvm. Screenshots go in the output folder.
set -euo pipefail

iso=$(realpath "$1")
out=$2
here=$(dirname "$(realpath "$0")")
mkdir -p "$out"
work=$(mktemp -d "${WORKDIR:-$PWD}/vmtest.XXXXXX")
trap 'kill "${vm:-}" 2>/dev/null || true; rm -rf "$work"' EXIT

qemu-img create -q -f qcow2 "$work/disk.qcow2" 80G
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"

# Anaconda reads its answers from any disk labelled OEMDRV that holds a ks.cfg.
truncate -s 8M "$work/answers.img"
mkfs.vfat -n OEMDRV "$work/answers.img" >/dev/null
mcopy -i "$work/answers.img" "$here/test.ks" ::ks.cfg

start_vm() {
  qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$work/vars.fd" \
    -drive file="$work/disk.qcow2",if=virtio,discard=unmap \
    -nic user,model=virtio-net-pci -device virtio-rng-pci -vga std -display none \
    -serial "file:$out/$1-serial.log" -monitor "unix:$work/monitor,server,nowait" "${@:2}" &
  vm=$!
}
shot() {
  echo "screendump $work/shot.ppm" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null 2>&1 || return 0
  sleep 1
  pnmtopng "$work/shot.ppm" > "$out/$1.png" 2>/dev/null || true
}

echo "Installing"
last_size=
idle=0
start_vm install -drive file="$iso",media=cdrom,readonly=on -drive file="$work/answers.img",format=raw,if=virtio
for minute in $(seq -w 1 40); do
  sleep 60
  kill -0 "$vm" 2>/dev/null || break
  shot "install-$minute"
  # Give up early if nothing has been written to the disk for 8 minutes.
  size=$(du -k "$work/disk.qcow2" | cut -f1)
  if [[ $size == "$last_size" ]]; then
    idle=$((idle + 1))
    if ((idle >= 8)); then
      echo "Stuck: nothing written to the disk for $idle minutes (${size} KB so far). See install-$minute.png" >&2
      exit 1
    fi
  else
    idle=0
    last_size=$size
  fi
done
if kill -0 "$vm" 2>/dev/null; then
  echo "The installer hadn't finished after 40 minutes" >&2
  exit 1
fi
wait "$vm"
echo "The installer turned the machine off after about $((10#$minute)) minutes"
qemu-img info "$work/disk.qcow2" | grep 'disk size'

echo "Starting the installed system"
start_vm boot
for step in $(seq -w 1 20); do
  sleep 15
  kill -0 "$vm" 2>/dev/null || { echo "The installed system turned itself off" >&2; exit 1; }
  shot "boot-$step"
done
echo "Still running after 5 minutes. Check the screenshots to see what it shows."
