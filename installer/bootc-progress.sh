#!/usr/bin/env bash
# Stands in for "bootc" inside the installer, so the screen shows how much of Orrery has downloaded.
# bootc hides its own progress bar when Anaconda runs it, so a slow download looks frozen. This runs the real bootc
# and adds a line every 15 seconds, worked out from what the network has received.
# It also turns on disk compression in the installed system's start-up options. bootc only carries over the name of the
# btrfs subvolume, so on btrfs this hands it the disk and the full options itself. On other disks bootc decides, as before:
# a btrfs option there would stop the machine from starting.
real=${ORRERY_REAL_BOOTC:-/usr/libexec/orrery-installer/bootc}
net=${ORRERY_NET:-/sys/class/net}
every=${ORRERY_EVERY:-15}
[[ $1 == install && $2 == to-filesystem ]] || exec -a bootc "$real" "$@"

options=("$@")
target=${!#}
if [[ $(findmnt -nro FSTYPE --target "$target") == btrfs && " $* " != *root-mount-spec* && " $* " != *rootflags=* ]]; then
  uuid=$(findmnt -nro UUID --target "$target")
  subvol=$(findmnt -nro OPTIONS --target "$target" | tr , '\n' | sed -n 's/^subvol=//p')
  if [[ -n $uuid && -n $subvol ]]; then
    options+=("--root-mount-spec=UUID=$uuid" "--karg=rootflags=subvol=$subvol,compress=zstd:1")
  else
    echo "Couldn't read the disk's ID or subvolume, so leaving its start-up options to bootc" >&2
  fi
fi

received() {
  local sum=0 n f
  for f in "$net"/*/statistics/rx_bytes; do
    [[ $f == */lo/* ]] && continue
    read -r n < "$f" && sum=$((sum + n))
  done 2>/dev/null
  echo "$sum"
}
gb() { printf '%d.%d' $(($1 / 1000000000)) $(($1 % 1000000000 / 100000000)); }

show() {
  local total=0 start=0 last=0 last_time=0 now now_time done_ speed line='' part=''
  while true; do
    if IFS= read -r -t "$every" part; then
      line+=$part
      printf '%s\n' "$line"
      # For example: "layers already present: 0; layers needed: 128 (4.9 GB)". The space may be a non-breaking one.
      if [[ $line =~ layers\ needed:\ [0-9]+\ \(([0-9]+)([.,]([0-9]))?[^0-9]*GB\) ]]; then
        total=$((BASH_REMATCH[1] * 1000000000 + ${BASH_REMATCH[3]:-0} * 100000000))
        start=$(received) last=$start last_time=$SECONDS
      elif [[ $line == *"Fetched layers"* ]]; then
        total=0
      fi
      line=
    elif (($? > 128)); then
      line+=$part
      ((total > 0)) || continue
      now=$(received) now_time=$SECONDS
      done_=$((now - start))
      ((done_ > total)) && done_=$total
      speed=$(((now - last) / (now_time > last_time ? now_time - last_time : 1) / 100000))
      # The last few minutes are unpacking, with next to nothing coming in.
      if ((speed == 0 && done_ > total / 100 * 95)); then
        echo "downloaded. Now unpacking Orrery, which takes a few minutes."
        continue
      fi
      printf 'downloaded %s of about %s GB (%d.%d MB/s). This can take hours on a slow connection.\n' \
        "$(gb "$done_")" "$(gb "$total")" $((speed / 10)) $((speed % 10))
      last=$now last_time=$now_time
    else
      [[ -z $line$part ]] || printf '%s\n' "$line$part"
      break
    fi
  done
}

"$real" "${options[@]}" 2>&1 | show
exit "${PIPESTATUS[0]}"
