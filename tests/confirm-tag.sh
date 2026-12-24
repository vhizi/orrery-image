#!/usr/bin/env bash
# Does a tag really point to the image that was just tested? Usage: tests/confirm-tag.sh ghcr.io/owner/image:tag sha256:...
# Exit codes: 0 yes, 1 no, 2 the registry never answered, so it isn't known.
set -uo pipefail
answer=
for try in 1 2 3 4; do # once, and then three more times
  ((try == 1)) || sleep "${WAIT:-15}"
  # --no-tags: without it, skopeo also lists every tag, which is an extra request that can fail.
  if ! answer=$(skopeo inspect --no-tags --format '{{.Digest}}' "docker://$1"); then
    echo "Try $try: no answer"
    answer=
    continue
  fi
  echo "Try $try: $1 is $answer"
  [[ $answer == "$2" ]] && exit 0
done
[[ -n $answer ]] || exit 2
echo "It should be $2"
exit 1
