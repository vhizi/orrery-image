#!/bin/bash
# Tries build_files/mesa32.sh inside the base image. Usage: mesa32.sh supplier | copies URL
# Folders: /ctx is build_files, /out is where "supplier" leaves negativo17's newest drivers and "copies" compares with them.
set -uo pipefail
failed=0
try() { # try what ends-with says [VAR=value...] version
  local what=$1 want=$2 says=$3 got=0; shift 3
  local version=${*: -1}
  mkdir -p /tmp/got; env "${@:1:$#-1}" /ctx/mesa32.sh /tmp/got "$version" > /tmp/said 2>&1 || got=1
  if [[ $got == "$want" ]] && grep -qF -- "$says" /tmp/said; then echo "ok: $what"; else echo "FAIL: $what"; tail -25 /tmp/said; failed=1; fi
}
newest() { basename /out/mesa-dri-drivers-*.i686.rpm .i686.rpm | sed 's/^mesa-dri-drivers-//'; }
if [[ $1 == supplier ]]; then
  version=$(dnf5 -q repoquery --repo=fedora-multimedia --latest-limit=1 --qf '%{version}-%{release}\n' mesa-dri-drivers.i686 | tail -1)
  echo "The base has $(rpm -q --qf '%{VERSION}-%{RELEASE}' mesa-dri-drivers). negativo17's newest is $version."
  try "negativo17's own files" 0 ': from negativo17.' "$version"
  cp /tmp/got/*.rpm /out/
else
  version=$(newest)
  hidden=ORRERY_SUPPLIER=fedora # a supplier without negativo17's files
  try "our copy, when negativo17 doesn't have them, and it says so" 0 'from OUR OWN COPY' $hidden "ORRERY_COPIES=$2" "$version"
  for file in /out/*.rpm; do cmp "$file" "/tmp/got/$(basename "$file")" || failed=1; done
  mkdir -p /tmp/copies; cp /out/*.rpm /tmp/copies/; here="ORRERY_COPIES=file:///tmp/copies"
  egl=/tmp/copies/mesa-libEGL-$version.i686.rpm
  printf 'x' | dd of="$egl" bs=1 seek=$(($(stat -c %s "$egl") - 5000)) conv=notrunc status=none
  try "a damaged file is refused" 1 "isn't signed with negativo17's key, or is damaged" $hidden "$here" "$version"
  cp "/out/mesa-libGL-$version.i686.rpm" "$egl"
  try "the wrong file under the right name is refused" 1 'is really mesa-libGL' $hidden "$here" "$version"
  rm "$egl"
  try "a missing file stops it" 1 'No 32-bit graphics drivers match' $hidden "$here" "$version"
  # Fedora's build with the same name and number as negativo17's
  old=26.2.8-1.fc45
  for name in dri-drivers vulkan-drivers libGL libEGL libgbm filesystem; do
    curl -fsSL --retry 3 -o "/tmp/copies/mesa-$name-$old.i686.rpm" \
      "https://kojipkgs.fedoraproject.org/packages/mesa/26.2.8/1.fc45/i686/mesa-$name-$old.i686.rpm" || failed=1
  done
  try "Fedora's files with the same names are refused" 1 "isn't signed with negativo17's key" "$here" "$old"
fi
exit $failed
