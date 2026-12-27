#!/bin/bash
# Keeps the 32-bit graphics drivers a good build used, as a GitHub release named after their version, and deletes the copies
# the base has moved past. Usage: keep-mesa32.sh FOLDER. Needs GH_TOKEN and GH_REPO. build_files/mesa32.sh fetches them.
set -euo pipefail
prefix=${ORRERY_PREFIX:-mesa-32bit-}
shopt -s nullglob
files=("$1"/mesa-*.i686.rpm)
[[ ${#files[@]} -gt 0 ]] || { echo "This build used no drivers of ours, so there's nothing to keep."; exit 0; }
version=$(basename "$1"/mesa-dri-drivers-*.i686.rpm .i686.rpm); version=${version#mesa-dri-drivers-}
[[ $version =~ ^[0-9][A-Za-z0-9._-]+$ ]]
tag=$prefix$version

have=$(gh release view "$tag" --json assets --jq '.assets | length' 2> /dev/null || echo 0)
if [[ $have != "${#files[@]}" ]]; then
  gh release view "$tag" > /dev/null 2>&1 || gh release create "$tag" --target "${GITHUB_SHA:?}" --prerelease --latest=false \
    --title "32-bit graphics drivers $version" \
    --notes "Not a release of Orrery. These are negativo17's own files, signed with their key, kept so that Orrery can still be built after negativo17 moves to a newer version. Deleted when Orrery's base moves on."
  gh release upload "$tag" "${files[@]}" --clobber
fi
[[ $(gh release view "$tag" --json assets --jq '.assets | length') == "${#files[@]}" ]]
echo "Kept: $tag"

# Only ever touches releases whose names start with our prefix and a number.
gh release list --limit 200 --json tagName --jq '.[].tagName' | while read -r old; do
  [[ $old == "$prefix"[0-9]* && $old != "$tag" ]] || continue
  gh release delete "$old" --cleanup-tag --yes < /dev/null
  echo "Deleted, because the base has moved past it: $old"
done
