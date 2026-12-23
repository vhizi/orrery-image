#!/bin/bash
# Orrery's look. The files come from branding/ (see its README). So far: the start-up screen.
set -ouex pipefail

# Plymouth draws the start-up screen. Its "script" add-on isn't in the base; "label" draws the text.
dnf5 -y install --setopt=install_weak_deps=False plymouth-plugin-script plymouth-plugin-label
cp -r /ctx/branding/plymouth/orrery /usr/share/plymouth/themes/orrery
chmod -R u=rwX,go=rX /usr/share/plymouth/themes/orrery
plymouth-set-default-theme orrery
[[ $(plymouth-set-default-theme) == orrery ]]

# The start-up screen runs before the disk is unlocked, so it has to be inside the start-up files. Rebuilt the same way as
# the base does it: https://github.com/ublue-os/main/blob/main/build_files/initramfs.sh
kernel=$(rpm -q --qf '%{evr}.%{arch}' kernel-core)
export DRACUT_NO_XATTR=1
dracut --no-hostonly --kver "$kernel" --reproducible --add ostree -f "/usr/lib/modules/$kernel/initramfs.img"
chmod 0600 "/usr/lib/modules/$kernel/initramfs.img"
lsinitrd "/usr/lib/modules/$kernel/initramfs.img" > /tmp/initrd.txt
for file in plymouth/script.so plymouth/label-freetype.so themes/orrery/orrery.script themes/orrery/wordmark.png usr/lib/ostree/ostree-prepare-root; do
  grep -q "$file" /tmp/initrd.txt || { echo "$file is missing from the start-up files" >&2; exit 1; }
done
