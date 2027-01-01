#!/usr/bin/env bash
# Fails if any private source file is in the finished image, in any layer. Usage: check-private.sh SOURCE IMAGE
# It prints numbers and never names, because this log is public.
set -euo pipefail
source=$1 image=$2 work=$(mktemp -d)
# By content: everything private, except what has to ship as it is (KWin only takes scripts as text, and these are settings files)
find "$source" -type f -size +0 ! -path '*/kwin/*' ! -name '*.desktop' ! -name '*.portal' ! -name '*.service' -exec sha256sum {} + | cut -d' ' -f1 | sort -u > "$work/private"
[[ $(wc -l < "$work/private") -ge 5 ]] || { echo "::error::There's no private source to compare with, so this proves nothing."; exit 1; }
# Only files of the same size can be the same
sizes=$(find "$source" -type f -size +0 -printf '-o -size %sc\n' | sort -u | tr '\n' ' ')
podman run --rm --network=none "$image" bash -c "find / -xdev \( -path /proc -o -path /sys \) -prune -o -type f \( ${sizes#-o } \) -exec sha256sum {} +" |
  cut -d' ' -f1 | sort -u > "$work/image"
[[ $(wc -l < "$work/image") -ge 20 ]] || { echo "::error::Hardly any files were compared, so this proves nothing."; exit 1; }
if [[ $(comm -12 "$work/private" "$work/image" | wc -l) != 0 ]]; then echo "::error::A private source file is in the image."; exit 1; fi
# By place, in every layer, because a file that was deleted later would still be in an earlier one
podman save --format oci-dir -o "$work/layers" "$image" > /dev/null
layers=0
for blob in "$work"/layers/blobs/sha256/*; do
  tar -tf "$blob" > "$work/names" 2> /dev/null || continue
  layers=$((layers + 1))
  if grep -qE '^(\./)?(src|private)(/|$)' "$work/names"; then echo "::error::A layer has the folder the source was in."; exit 1; fi
done
[[ $layers -ge 2 ]] || { echo "::error::No layers were read, so this proves nothing."; exit 1; }
echo "ok: none of the $(wc -l < "$work/private") private source files is in the image or its $layers layers"
rm -rf "$work"
