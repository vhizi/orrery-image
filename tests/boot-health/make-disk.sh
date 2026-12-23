#!/usr/bin/env bash
# Installs an image on a new disk file, laid out the way Orrery's installer does it: an EFI partition, a separate ext4
# /boot, and btrfs for the rest. (bootc's own "to-disk" puts /boot inside btrfs, which our installer never does.)
# LAYOUT=btrfs-boot leaves out the separate /boot, so it's inside btrfs, where the boot menu can't save its count.
# LAYOUT=encrypted encrypts everything but /boot, with the throwaway password "orrerytest".
# EXTRA_KARG adds one more start-up setting.
# Usage: sudo tests/boot-health/make-disk.sh image target-imgref public-key disk.raw
set -euo pipefail
image=$1 target=$2 key=$(realpath "$3") disk=$4
truncate -s 60G "$disk"
sfdisk -q "$disk" <<'P'
label: gpt
size=1MiB, type=21686148-6449-6E6F-744E-656564454649
size=600MiB, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B
size=2GiB, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4
type=0FC63DAF-8483-4772-8E79-3D69D8477DE4
P
loop=$(losetup -fP --show "$disk")
root=$(mktemp -d)
trap 'umount -R "$root" 2>/dev/null || true; cryptsetup close orrery-test-disk 2>/dev/null || true; losetup -d "$loop"' EXIT
udevadm settle
mkfs.vfat -F 32 "${loop}p2" > /dev/null
mkfs.ext4 -q "${loop}p3"
main=${loop}p4
luks=()
if [[ ${LAYOUT:-normal} == encrypted ]]; then
  printf orrerytest | cryptsetup luksFormat -q "$main" -
  printf orrerytest | cryptsetup open "$main" orrery-test-disk -
  luks=(--karg "rd.luks.uuid=$(cryptsetup luksUUID "$main")")
  main=/dev/mapper/orrery-test-disk
fi
mkfs.btrfs -q "$main"
mount "$main" "$root"
# The boot menu can't find its settings if /boot is inside a subvolume, so that layout has none, like bootc's own.
if [[ ${LAYOUT:-normal} != btrfs-boot ]]; then
  btrfs -q subvolume create "$root/root"
  umount "$root"
  mount -o subvol=root "$main" "$root"
fi
mkdir "$root/boot"
if [[ ${LAYOUT:-normal} != btrfs-boot ]]; then mount "${loop}p3" "$root/boot"; fi
mkdir "$root/boot/efi"
mount "${loop}p2" "$root/boot/efi"
podman run --rm --privileged --pid=host --security-opt label=disable -v /dev:/dev \
  -v /var/lib/containers:/var/lib/containers -v "$root:/target" -v "$key:/key.pub:ro" "$image" \
  bootc install to-filesystem --generic-image --skip-finalize --karg systemd.firstboot=off \
  --karg console=tty0 --karg console=ttyS0 "${luks[@]}" ${EXTRA_KARG:+--karg "$EXTRA_KARG"} --root-ssh-authorized-keys /key.pub --target-imgref "$target" /target
sync
