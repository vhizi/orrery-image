#!/usr/bin/env bash
# Checks bootc-progress.sh with a pretend bootc and a pretend network card. Takes a few seconds.
set -uo pipefail
here=$(dirname "$(realpath "$0")")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/net/eth0/statistics" "$work/net/lo/statistics"
echo 1000000000 > "$work/net/eth0/statistics/rx_bytes"
echo 9000000000 > "$work/net/lo/statistics/rx_bytes"
cat > "$work/bootc" <<'B'
#!/usr/bin/env bash
if [[ $1 != install ]]; then echo "args: $*"; exit 3; fi
echo "layers already present: 0; layers needed: 128 (4.9 GB)"
sleep 1.5; echo 2300000000 > "$NETDIR/eth0/statistics/rx_bytes"; sleep 1.5
echo 5900000000 > "$NETDIR/eth0/statistics/rx_bytes"; sleep 2.5
echo "Fetched layers: 4.56 GiB in 2 minutes"; sleep 2.5
echo "error: something broke" >&2; exit 7
B
chmod +x "$work/bootc"
export NETDIR="$work/net" ORRERY_NET="$work/net" ORRERY_REAL_BOOTC="$work/bootc" ORRERY_EVERY=1
failed=0
check() { local what=$1; shift; if "$@"; then echo "PASS: $what"; else echo "FAIL: $what"; failed=1; fi; }
out=$(bash "$here/bootc-progress.sh" install to-filesystem --x); code=$?
echo "$out"
check "bootc's own exit code is passed on" [ "$code" = 7 ]
check "The download so far is shown" grep -q 'downloaded 1.3 of about 4.9 GB' <<< "$out"
check "After the download it says it's unpacking" grep -q 'Now unpacking' <<< "$out"
check "bootc's own error is still the last line" [ "$(tail -1 <<< "$out")" = "error: something broke" ]
check "It stops when the download is done" [ "$(sed -n '/Fetched layers/,$p' <<< "$out" | grep -c downloaded)" = 0 ]
out=$(bash "$here/bootc-progress.sh" status --json); code=$?
check "Every other bootc command is untouched" [ "$out $code" = "args: status --json 3" ]
exit "$failed"
