#!/bin/sh
# Installs Orrery's KDE themes into an image. Run at image build time from the branding/ folder's parent:
#   sh branding/source/install-kde.sh /          (or a staging root)
# Copies the 14 look-and-feel packages, colour schemes and wallpaper packages, and puts each theme's wallpaper
# pictures from branding/wallpapers/ into its wallpaper package.
set -eu
ROOT=${1:?give the root to install into}
B=$(cd "$(dirname "$0")/.." && pwd)
S=$ROOT/usr/share
mkdir -p "$S/plasma/look-and-feel" "$S/color-schemes" "$S/wallpapers"
cp -r "$B"/kde/look-and-feel/org.orrery.* "$S/plasma/look-and-feel/"
cp "$B"/kde/color-schemes/Orrery*.colors "$S/color-schemes/"
mkdir -p "$S/konsole" && cp "$B"/kde/konsole/Orrery*.colorscheme "$S/konsole/"
mkdir -p "$S/sounds" && cp -r "$B"/kde/sounds/orrery-* "$S/sounds/"   # one sound theme per sound set
mkdir -p "$S/icons" && cp -r "$B"/kde/cursors/Orrery* "$S/icons/"   # cursor themes; -r keeps the alias symlinks
for d in "$B"/kde/wallpapers/Orrery*; do
  n=$(basename "$d"); stem=$(cat "$d/source")
  mkdir -p "$S/wallpapers/$n/contents/images"
  cp "$d/metadata.json" "$S/wallpapers/$n/"
  for size in 1920x1080 2560x1440 3840x2160 3840x2400; do
    cp "$B/wallpapers/$stem-$size.jpg" "$S/wallpapers/$n/contents/images/$size.jpg"
  done
  cp "$B/wallpapers/$stem-1920x1080.jpg" "$S/wallpapers/$n/contents/screenshot.jpg"
done
