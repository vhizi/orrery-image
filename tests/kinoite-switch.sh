#!/usr/bin/env bash
# Rehearses moving a stock Fedora Kinoite machine onto Orrery and back again, in a throwaway virtual machine.
# Usage: tests/kinoite-switch.sh path/to/kinoite.qcow2 output-folder
# ORRERY_TAG chooses which Orrery to test (default: latest). ORRERY_DIGEST, if set, must match what boots.
# Needs qemu, OVMF, socat, jq, ssh and /dev/kvm. Screenshots, logs and results go in the output folder.
set -euo pipefail

image=ghcr.io/vhizi/orrery
tag=${ORRERY_TAG:-latest}
base=$(realpath "$1")
mkdir -p "$2"
out=$(realpath "$2")
work=$(mktemp -d "${WORKDIR:-$PWD}/vmtest.XXXXXX")
results=$out/results.txt
failed=0
: > "$results"

say() { printf '[%4ds] %s\n' "$SECONDS" "$*" | tee -a "$results"; }
# check "what should be true" command...   Records a pass or a fail and carries on.
check() {
  local what=$1; shift
  if "$@"; then say "PASS: $what"; else say "FAIL: $what"; failed=1; fi
}
die() { say "FAIL: $*"; exit 1; }

# --- Getting in. A key and password made here and thrown away with the machine. ---
ssh-keygen -q -t ed25519 -N '' -C throwaway -f "$work/key"
password=$(openssl rand -hex 6)
guest() {
  ssh -n -i "$work/key" -p 2222 -o IdentitiesOnly=yes -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 \
    -o ServerAliveInterval=15 -o ServerAliveCountMax=8 root@127.0.0.1 "$@"
}
# Fedora desktops may leave sshd off, so ask systemd to start it, in this machine only.
sshd_on=$(printf '[Unit]\nWants=sshd.service\n' | base64 -w0)
key=$(base64 -w0 < "$work/key.pub")

shot() {
  echo "screendump $out/$1.png -f png" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null 2>&1 || true
  sleep 1
}
type_line() {
  local i
  for ((i = 0; i < ${#1}; i++)); do
    echo "sendkey ${1:i:1}" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null
    sleep 0.2
  done
  echo "sendkey ret" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null
}

wait_for_ssh() {
  local old=$1 start=$SECONDS now
  while ((SECONDS - start < 600)); do
    kill -0 "$vm" 2>/dev/null || die "the virtual machine stopped"
    now=$(guest cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)
    if [[ -n $now && $now != "$old" ]]; then
      say "Up and reachable after $((SECONDS - start)) seconds"
      return
    fi
    sleep 3
  done
  shot unreachable
  die "couldn't reach the machine within 10 minutes"
}
reboot_guest() {
  local id
  id=$(guest cat /proc/sys/kernel/random/boot_id)
  guest systemctl reboot || true
  wait_for_ssh "$id"
}

# record name   Saves everything worth knowing about the running system.
record() {
  guest bootc status --json > "$out/$1-bootc.json" 2>"$out/$1-bootc.err" || true
  guest '
    for c in "bootc status" "rpm-ostree status -v" "ostree admin status" "cat /usr/lib/os-release" \
      "uname -r" "cat /proc/cmdline" "getenforce" "bootc --version" "df -h /sysroot /boot /boot/efi" \
      "systemctl is-system-running" "systemctl --failed --no-pager" "systemctl get-default" \
      "systemctl is-active graphical.target display-manager.service" \
      "systemctl status display-manager.service --no-pager -n 5" "loginctl list-sessions --no-pager" \
      "systemd-analyze"; do
      echo "### $c"; $c 2>&1; echo
    done' > "$out/$1-status.txt" || true
  guest journalctl -b --no-pager > "$out/$1-journal.txt" 2>/dev/null || true
}
field() { jq -r "$2 // empty" "$out/$1-bootc.json"; }
is() { [[ $1 == "$2" ]] || { echo "  expected '$2', got '$1'"; return 1; }; }

finish() {
  local code=$?
  set +e
  shot last-screen
  [[ -n ${vm:-} ]] && kill "$vm" 2>/dev/null
  rm -rf "$work"
  say "Finished with exit code $code"
}
trap finish EXIT

# --- The machine: UEFI without Secure Boot, 4 cores, 8 GB, 80 GB disk. ---
qemu-img create -q -f qcow2 -F qcow2 -b "$base" "$work/disk.qcow2" 80G
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"
qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
  -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive file="$work/disk.qcow2",if=virtio,discard=unmap \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-rng-pci -vga virtio -display none \
  -smbios "type=11,value=io.systemd.credential.binary:ssh.authorized_keys.root=$key" \
  -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$sshd_on" \
  -serial "file:$out/serial.log" -monitor "unix:$work/monitor,server,nowait" &
vm=$!

say "== 1. Stock Kinoite =="
wait_for_ssh none
guest 'timeout 300 systemctl is-system-running --wait' || true
# The downloaded disk is small, so use the space the bigger virtual disk gives it.
guest 'set -e
  part=$(findmnt -no SOURCE /var | sed "s/\[.*//"); disk=/dev/$(lsblk -no PKNAME "$part"); num=${part##*[!0-9]}
  echo ", +" | sfdisk --no-reread --force -N "$num" "$disk"
  partx -u "$disk"
  case $(findmnt -no FSTYPE /var) in
    btrfs) btrfs filesystem resize max /var ;;
    xfs) xfs_growfs /var ;;
    ext4) resize2fs "$part" ;;
  esac
  lsblk -f; df -h /var' > "$out/1-grow-disk.txt" 2>&1 || die "couldn't grow the disk (see 1-grow-disk.txt)"
# This ready-made disk treats every start as its first, which resets services to their defaults each time and hides
# what a real machine would run. Take that setting away, in this throwaway machine only, never in the image.
guest 'cat /proc/cmdline; ls -la /boot/ignition.firstboot; rpm-ostree kargs' > "$out/1-first-start-setting.txt" 2>&1 || true
guest 'rm -f /boot/ignition.firstboot && rpm-ostree kargs --delete-if-present=ignition.firstboot \
  --delete-if-present=systemd.condition-first-boot=true' \
  >> "$out/1-first-start-setting.txt" 2>&1 || die "couldn't remove the first-start setting"
reboot_guest
guest 'timeout 300 systemctl is-system-running --wait' || true
real_start() { guest '! grep -Eq "ignition.firstboot|condition-first-boot" /proc/cmdline'; }
real_start || die "Kinoite still treats every start as its first"
# An ordinary account, as a real machine would have.
guest "useradd -m -G wheel tester && echo 'tester:$password' | chpasswd"
# Leave KDE's first-time setup as it would be after someone finished it: marked as done, and its automatic
# sign-in removed. Only ever done in this throwaway machine, never in the image.
guest 'touch /etc/plasma-setup-done && rm -f /etc/plasmalogin.conf.d/99-plasma-setup.conf /etc/sddm.conf.d/99-plasma-setup.conf' \
  || die "couldn't mark KDE's first-time setup as done"
record 1-kinoite
shot 1-kinoite
kinoite=$(field 1-kinoite .status.booted.ostree.checksum)
[[ -n $kinoite ]] || die "couldn't read which system is running"
say "Kinoite deployment: $kinoite"
guest cat /etc/containers/policy.json > "$out/1-kinoite-policy.json" || true

say "== 2. Switch =="
# Pinned, so later Orrery updates can't clear Kinoite out of the boot menu.
guest ostree admin pin 0 || die "couldn't pin Kinoite"
say "Disk before: $(guest df -h --output=used,avail /sysroot | tail -1)"
if guest bootc switch --enforce-container-sigpolicy "$image:$tag" > "$out/2-switch-enforced.log" 2>&1; then
  say "NOTE: switching with --enforce-container-sigpolicy worked"
else
  say "NOTE: switching with --enforce-container-sigpolicy was refused: $(tail -1 "$out/2-switch-enforced.log")"
  start=$SECONDS
  if guest bootc switch "$image:$tag" > "$out/2-switch.log" 2>&1; then
    say "PASS: plain bootc switch, in $((SECONDS - start)) seconds"
  else
    tail -20 "$out/2-switch.log"
    die "plain bootc switch"
  fi
fi
say "Disk after: $(guest df -h --output=used,avail /sysroot | tail -1)"
record 2-switched

say "== 3. Orrery =="
reboot_guest
record 3-orrery-early
# Bazzite's hardware setup restarts the machine once, after saving start-up settings. So wait until the machine has
# finished starting, and is still on that same start 20 seconds later.
settled= now=
for ((step = 1; step <= 36; step++)); do
  ((step <= 6)) && shot "3-orrery-$((step * 20))s"
  sleep 20
  kill -0 "$vm" 2>/dev/null || die "the virtual machine stopped"
  now=$(guest 'case $(systemctl is-system-running) in running | degraded) cat /proc/sys/kernel/random/boot_id ;; esac' 2>/dev/null) || true
  ((step >= 6)) && [[ -n $now && $now == "$settled" ]] && break
  settled=$now
done
[[ -n $now && $now == "$settled" ]] || die "Orrery didn't finish starting within 12 minutes"
record 3-orrery
check "Orrery is the running system" is "$(field 3-orrery .status.booted.image.image.image)" "$image:$tag"
if [[ -n ${ORRERY_DIGEST:-} ]]; then
  check "It is exactly the build being tested" is "$(field 3-orrery .status.booted.image.imageDigest)" "$ORRERY_DIGEST"
fi
check "It calls itself Orrery" guest 'grep -qx "PRETTY_NAME=\"Orrery\"" /usr/lib/os-release'
# It isn't always the next entry down: Bazzite's hardware setup restarts the machine, which adds a second Orrery entry.
pinned='[.status | .rollback, (.otherDeployments // [])[] | select(. != null and .pinned) | .ostree.checksum] | first'
check "Kinoite is still there to go back to, and pinned" is "$(field 3-orrery "$pinned")" "$kinoite"
check "The graphical login started" guest 'systemctl is-active graphical.target display-manager.service'
check "This start isn't treated as a first start" real_start
# ran_ok name   The service was really started on this start, and ended without an error.
ran_ok() {
  guest "systemctl show -p ActiveState,Result,ExecMainStatus,ConditionResult $1
    [ \"\$(systemctl show -P Result $1)\" = success ] && [ \"\$(systemctl show -P ExecMainStartTimestampMonotonic $1)\" -gt 0 ] \
    && [ \"\$(systemctl show -P ExecMainStatus $1)\" = 0 ]"
}
# Hardware setup is Bazzite's own, so the bespoke image doesn't have it.
if [[ $tag == bespoke* ]]; then
  timer=rpm-ostreed-automatic.timer
else
  timer=uupd.timer
  check "Bazzite's hardware setup ran without errors" ran_ok bazzite-hardware-setup.service
  check "Bazzite's hardware setup finished its work" \
    guest '[ "$(cat /etc/bazzite/hws_version)" = "$(sed -n "s/^HWS_VER=//p" /usr/libexec/bazzite-hardware-setup)" ]'
fi
check "The start-up health check ran without errors" ran_ok greenboot-healthcheck.service
check "The automatic update timer is running ($timer)" guest "systemctl is-active $timer && systemctl is-enabled $timer"
guest 'systemctl list-timers --all --no-pager; journalctl --no-pager -u bazzite-hardware-setup -u greenboot-healthcheck' \
  > "$out/3-orrery-services.txt" 2>&1 || true
failed_units=$(guest 'systemctl --failed --plain --no-legend' | awk '{print $1}' | xargs)
say "Failed services: $failed_units"
if [[ $tag == bespoke* ]]; then
  check "Nothing failed to start" is "$failed_units" ""
  check "The service that can't work on a composefs / is off" is "$(guest systemctl is-enabled systemd-remount-fs.service)" masked
  check "KDE's own first run and Welcome Center are gone" guest '! rpm -q plasma-setup && ! rpm -q plasma-welcome && ! rpm -q plasma-welcome-fedora'
  # As if KDE's first run had been interrupted before the switch.
  guest 'for d in plasmalogin sddm; do mkdir -p /etc/$d.conf.d; printf "[Autologin]\nUser=plasma-setup\n" > /etc/$d.conf.d/99-plasma-setup.conf; done
    systemd-tmpfiles --remove --boot orrery-first-run.conf' || true
  check "A sign-in setting it left behind is cleared" guest '! ls /etc/plasmalogin.conf.d/99-plasma-setup.conf /etc/sddm.conf.d/99-plasma-setup.conf 2>/dev/null'
  check "KDE is told the system is called Orrery" guest '. /etc/os-release && [ "$NAME" = Orrery ]'
  check "mcelog is off" guest '! systemctl is-active -q mcelog.service && ! systemctl is-enabled -q mcelog.service'
  check "rasdaemon is recording hardware errors" \
    guest 'systemctl is-active rasdaemon.service && ls /var/lib/rasdaemon/ras-mc_event.db'
  # It sometimes gave up quietly at start-up. Start it from nothing 20 times, as a restart of the machine would.
  check "And it starts properly 20 times out of 20" guest 'd=/sys/kernel/tracing/instances/rasdaemon
    for n in $(seq 20); do
      systemctl stop rasdaemon.service; systemctl reset-failed rasdaemon.service 2>/dev/null
      for _ in 1 2 3 4 5; do rmdir $d && break; sleep 0.2; done
      if [ -e $d ]; then echo "start $n: the folder could not be removed"; exit 1; fi
      systemctl start rasdaemon.service; sleep 0.5
      systemctl is-active -q rasdaemon.service || { echo "start $n: it gave up"; exit 1; }
    done'
  check "Its folder is there, with recording of processor, memory and disk errors switched on" guest 'cd /sys/kernel/tracing/instances/rasdaemon &&
    for e in mce/mce_record ras/mc_event block/block_rq_error; do echo "$e: $(cat events/$e/enable)"; [ "$(cat events/$e/enable)" = 1 ] || exit 1; done'
  # Cause a real error, and find it in the records: a pretend disk, kept in a file that has run out of room, can't be written to.
  guest 'mkdir -p /run/tiny && mount -t tmpfs -o size=1M tmpfs /run/tiny && truncate -s 16M /run/tiny/disk && disk=$(losetup -f --show /run/tiny/disk)
    lsblk -dno MAJ:MIN $disk | xargs > /run/pretend-disk
    dd if=/dev/urandom of=$disk bs=64k count=64 oflag=direct; sleep 10
    losetup -d $disk; umount /run/tiny; journalctl -b -k --no-pager -q | grep "I/O error\|space allocation" | tail -3' > "$out/3-orrery-disk-error.txt" 2>&1 || true
  guest cat /var/lib/rasdaemon/ras-mc_event.db > "$work/errors.db" || true
  recorded=$(python3 -c 'import sqlite3, sys
for row in sqlite3.connect(sys.argv[1]).execute("select dev, error, count(*) from disk_errors where dev = ? group by dev, error", (sys.argv[2],)): print(*row)' \
    "$work/errors.db" "$(guest cat /run/pretend-disk)" 2>&1 | tee -a "$out/3-orrery-disk-error.txt") || recorded=
  check "A disk error caused on purpose is in its records ($recorded)" grep -qE "^7:[0-9]+ .* [1-9][0-9]*$" <<< "$recorded"
fi
check "The compression service ran without errors" ran_ok orrery-compress-disk.service
disk=$(guest findmnt -no FSTYPE /var)
say "$(guest journalctl -b -u orrery-compress-disk -o cat --no-pager -q -t compress-disk | tail -1)"
if [[ $disk == btrfs ]]; then
  check "Compression is on for every btrfs mount" guest 'l=$(findmnt -l -t btrfs -no TARGET,OPTIONS); echo "$l"; ! grep -qv compress= <<< "$l"'
  # The kernel marks compressed pieces "encoded".
  check "New files are really stored compressed" guest 'f=/var/lib/orrery-compression-test; yes Orrery | head -c 64M > $f; sync $f
    p=$(filefrag -v $f | tail -n +4 | grep -v "extents\? found"); rm $f; [ -n "$p" ] && ! grep -qv encoded <<< "$p"'
else
  say "NOTE: this disk is $disk, so there's no compression to check here. The installer's test covers btrfs."
fi
say "Signature setting on the running system: $(field 3-orrery '.status.booted.image.image.signature | tojson')"

# Sign in, to see the desktop itself.
type_line "$password"
for step in 1 2 3; do sleep 30; shot "3-orrery-signed-in-$((step * 30))s"; done
guest 'loginctl list-sessions --no-pager; ps -eo user,comm | grep -E "kwin|plasma" | sort | uniq -c' \
  > "$out/3-orrery-session.txt" 2>&1 || true

check "The desktop appears after signing in" \
  guest 'pgrep -u tester -x plasmashell && pgrep -u tester -x kwin_wayland' > "$out/3-orrery-desktop.txt"
tail -1 "$results"

say "== 4. Are updates checked against Orrery's key? =="
guest cat /etc/containers/policy.json > "$out/4-orrery-policy.json" || true
# bootc's "signed" setting only looks at the default rule, so it wouldn't notice Orrery's own rule going missing.
check "The rule that Orrery must be signed with Orrery's key is there" jq -e '.transports.docker["ghcr.io/vhizi/orrery"]
  == [{type: "sigstoreSigned", keyPath: "/etc/pki/containers/orrery.pub", signedIdentity: {type: "matchRepository"}}]' "$out/4-orrery-policy.json"
check "And the key is Orrery's" is "$(guest cat /etc/pki/containers/orrery.pub)" "$(cat "$(dirname "$0")/../cosign.pub")"
check "Checking for updates works with Orrery's key" \
  guest 'bootc upgrade --check' > "$out/4-right-key.log" 2>&1
tail -3 "$out/4-right-key.log"
# Swap in somebody else's key: if signatures are really checked, the same request must now be refused.
openssl ecparam -name prime256v1 -genkey -noout | openssl ec -pubout > "$work/wrong.pub" 2>/dev/null
wrong=$(base64 -w0 < "$work/wrong.pub")
guest "cp -a /etc/pki/containers/orrery.pub /root/orrery.pub && echo $wrong | base64 -d > /etc/pki/containers/orrery.pub"
if guest 'bootc upgrade --check' > "$out/4-wrong-key.log" 2>&1; then
  say "FAIL: updates are NOT being checked: a wrong key was accepted"
  failed=1
else
  say "PASS: updates are being checked: a wrong key was refused: $(tail -1 "$out/4-wrong-key.log")"
fi
guest 'cat /root/orrery.pub > /etc/pki/containers/orrery.pub'
record 4-before-rollback

say "== 5. Back to Kinoite =="
# Choose the pinned Kinoite, wherever it is in the list, as someone would in the boot menu.
entry=$(guest rpm-ostree status --json | jq --arg k "$kinoite" '[.deployments[] | select(.staged | not)]
  | map(.pinned and (.checksum == $k or ."base-checksum" == $k)) | index(true) // empty')
[[ -n $entry ]] || die "the pinned Kinoite isn't in the list"
say "The pinned Kinoite is entry $entry, counting from 0"
if guest ostree admin set-default "$entry" > "$out/5-go-back.log" 2>&1; then say "PASS: chose the pinned Kinoite"; else
  cat "$out/5-go-back.log"; die "couldn't choose the pinned Kinoite"; fi
reboot_guest
guest 'timeout 300 systemctl is-system-running --wait' || true
sleep 20
record 5-kinoite-again
shot 5-kinoite-again
check "The same Kinoite is running again" is "$(field 5-kinoite-again .status.booted.ostree.checksum)" "$kinoite"
check "It calls itself Kinoite" guest 'grep -qi "^VARIANT_ID=kinoite" /usr/lib/os-release'
check "Orrery is kept as the other choice" is "$(field 5-kinoite-again .status.rollback.image.image.image)" "$image:$tag"
check "The graphical login started" guest 'systemctl is-active graphical.target display-manager.service'
say "Failed services: $(guest 'systemctl --failed --plain --no-legend' | awk '{print $1}' | xargs)"
# Can Kinoite still find its own updates? Recorded, not required.
guest 'ostree remote list; rpm-ostree upgrade --check' > "$out/5-kinoite-updates.txt" 2>&1 \
  || say "NOTE: Kinoite couldn't check for its own updates: $(tail -1 "$out/5-kinoite-updates.txt")"
say "Virtual disk size on the host: $(du -h "$work/disk.qcow2" | cut -f1) on top of the $(du -h "$base" | cut -f1) download"
exit "$failed"
