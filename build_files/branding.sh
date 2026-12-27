#!/bin/bash
# Orrery's look. The files come from branding/ (see its README).
set -ouex pipefail

# Plymouth draws the start-up screen. Its "script" add-on isn't in the base; "label" draws the text.
/ctx/packages.sh -y install --setopt=install_weak_deps=False plymouth-plugin-script plymouth-plugin-label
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

# The KDE themes, one for each Orrery theme, and the fonts they name.
sh /ctx/branding/source/install-kde.sh /
/ctx/packages.sh -y install --setopt=install_weak_deps=False ibm-plex-mono-fonts jetbrains-mono-fonts
install -Dm644 -t /usr/share/fonts/orrery /ctx/branding/fonts/*.ttf
install -Dm644 -t /usr/share/licenses/orrery-fonts /ctx/branding/fonts/OFL-*.txt
fc-cache -f
# Every font any theme names has to be here, whether for titles, text or code.
jq -r '.themes[].type | .display, .body, .mono' /ctx/branding/source/themes.json | cut -d, -f1 | tr -d "'" | sort -u > /tmp/fonts
[[ $(wc -l < /tmp/fonts) -ge 14 ]]
while read -r font; do fc-list -q "$font" || { echo "The font $font is missing" >&2; exit 1; }; done < /tmp/fonts
chmod -R u=rwX,go=rX /usr/share/plasma/look-and-feel/org.orrery.* /usr/share/wallpapers/Orrery* /usr/share/color-schemes/Orrery*
[[ $(find /usr/share/plasma/look-and-feel -maxdepth 1 -name 'org.orrery.*.desktop' | wc -l) == 14 ]]

# Orrery's icon, for the About page and Orrery's own apps, and the sign-in screen's background.
install -Dm644 /ctx/branding/logo/orrery-icon.svg /usr/share/icons/hicolor/scalable/apps/orrery.svg
for size in 16 22 24 32 48 64 128 256 512; do
  install -Dm644 "/ctx/branding/logo/png/orrery-icon-$size.png" "/usr/share/icons/hicolor/${size}x$size/apps/orrery.png"
done
install -Dm644 -t /usr/share/orrery/sign-in /ctx/branding/sign-in/orrery-sign-in-3840x2160.jpg

# The terminal banner, with the version the way the dated builds are named. Only an image with the start-up health check can
# say that it goes back by itself.
. /usr/lib/os-release
sed "s/{version}/$VERSION_ID.$(date -u +%Y%m%d)/" /ctx/branding/terminal/motd.txt > /usr/share/orrery/motd
if [[ ! -x /usr/libexec/orrery/boot-health ]]; then
  sed -i "s/^  If an update won't start,.*/  If an update won't start, choose the older Orrery in the boot menu./" /usr/share/orrery/motd
  grep -q 'boot menu' /usr/share/orrery/motd
fi

# Bazzite's Portal and announcements don't open at sign-in. This blocks the services systemd makes from their start-up files,
# so it also covers people who already have their own copy. On images without them it does nothing.
for app in 'bazzite\x2dportal' 'bazzite\x2dannouncement'; do ln -sf /dev/null "/usr/lib/systemd/user/app-$app@autostart.service"; done
