#!/bin/bash
# Gets the 32-bit graphics drivers that exactly match the base's 64-bit ones. "just build" runs this inside the base image,
# before the build. Usage: mesa32.sh FOLDER [VERSION]
# Their supplier, negativo17, only keeps its newest version. So after each good build we keep the ones it used
# (.github/keep-mesa32.sh), and use those when negativo17 no longer has them. Every file has to be signed with
# negativo17's key, 0C5D0F470484AE2FC40A9B6597F3008993E8909B, wherever it came from. Versions are never mixed.
set -euo pipefail
folder=$1
rm -f "$folder"/*.rpm
rpm -q steam > /dev/null && { echo "The base already has Steam and its drivers."; exit 0; }
version=${2:-$(rpm -q --qf '%{VERSION}-%{RELEASE}' mesa-dri-drivers)}
copies=${ORRERY_COPIES:-https://github.com/vhizi/orrery-image/releases/download/mesa-32bit-$version}
files=()
for name in dri-drivers vulkan-drivers libGL libEGL libgbm filesystem; do files+=("mesa-$name-$version.i686"); done

if "$(dirname "$0")/packages.sh" -y "--repo=${ORRERY_SUPPLIER:-fedora-multimedia}" download --destdir="$folder" "${files[@]}"; then
  echo "32-bit graphics drivers $version: from negativo17."
else
  echo "negativo17 isn't offering the 32-bit graphics drivers $version, so this looks for our own copy."
  rm -f "$folder"/*.rpm
  for file in "${files[@]}"; do
    curl -fsSL --retry 5 --retry-connrefused --connect-timeout 30 -o "$folder/$file.rpm" "$copies/$file.rpm" || {
      echo "::error::No 32-bit graphics drivers match the base's $version, at negativo17 or in our copies. Wait for a new base."
      exit 1
    }
  done
  echo "::notice::32-bit graphics drivers $version: from OUR OWN COPY, because negativo17 isn't offering them."
fi

keys=$(mktemp -d)
rpmkeys --dbpath "$keys" --import "$(dirname "$0")/keys/negativo17.asc"
for file in "${files[@]}"; do
  rpmkeys --dbpath "$keys" --define '_pkgverify_level all' -K -v "$folder/$file.rpm" ||
    { echo "::error::$file isn't signed with negativo17's key, or is damaged."; exit 1; }
  is=$(rpm --dbpath "$keys" -qp --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}' "$folder/$file.rpm")
  [[ $is == "$file" ]] || { echo "::error::$file.rpm is really $is."; exit 1; }
done
rm -r "$keys"
echo "All ${#files[@]} files are signed by negativo17 and are exactly $version."
