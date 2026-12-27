#!/bin/bash
# dnf5, but a Fedora mirror having a bad moment doesn't fail the build. Usage: packages.sh -y install NAME...
# When Fedora publishes updates, its mirror list can briefly name files that no mirror has yet. dnf tries them all within
# seconds and gives up, so this waits and asks again: after 1, 2, 4 and 8 minutes. Any other error fails straight away.
set -uo pipefail
said=$(mktemp)
trap 'rm -f "$said"' EXIT
for pause in ${ORRERY_PAUSES:-60 120 240 480 last}; do
  dnf5 --setopt=timeout=60 --setopt=retries=10 "$@" 2>&1 | tee "$said"
  result=${PIPESTATUS[0]}
  [[ $result == 0 ]] && exit 0
  grep -qE 'Failed to download|Usable URL not found|Curl error|No more mirrors|Cannot download' "$said" || exit "$result"
  [[ $pause == last ]] && break
  echo "The package servers aren't answering properly. Trying again in $pause seconds."
  sleep "$pause"
  dnf5 clean expire-cache || true
done
echo "The package servers still aren't answering properly, so the build stops here." >&2
exit "$result"
