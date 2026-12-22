#!/usr/bin/env bash
# Installs Orrery from the installer in a throwaway virtual machine, then starts the result.
# Usage: installer/test.sh path/to/installer.iso output-folder
# Needs qemu, OVMF, mtools, dosfstools, socat, netpbm, jq, ssh and /dev/kvm. Screenshots go in the output folder.
set -euo pipefail

iso=$(realpath "$1")
out=$2
here=$(dirname "$(realpath "$0")")
mkdir -p "$out"
work=$(mktemp -d "${WORKDIR:-$PWD}/vmtest.XXXXXX")
trap 'kill "${vm:-}" 2>/dev/null || true; rm -rf "$work"' EXIT

qemu-img create -q -f qcow2 "$work/disk.qcow2" 80G
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$work/vars.fd"

# Anaconda reads its answers from any disk labelled OEMDRV that holds a ks.cfg.
truncate -s 8M "$work/answers.img"
mkfs.vfat -n OEMDRV "$work/answers.img" >/dev/null
mcopy -i "$work/answers.img" "$here/test.ks" ::ks.cfg

# A key made here and thrown away with the machine, handed over from outside, so nothing is added to the installer.
ssh-keygen -q -t ed25519 -N '' -C throwaway -f "$work/key"
guest() {
  ssh -n -i "$work/key" -p 2222 -o IdentitiesOnly=yes -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 root@127.0.0.1 "$@"
}
failed=0
check() {
  local what=$1; shift
  if "$@"; then
    echo "PASS: $what" | tee -a "$out/results.txt"
  else
    echo "FAIL: $what" | tee -a "$out/results.txt"
    failed=1
  fi
}

start_vm() {
  qemu-system-x86_64 -machine q35,accel=kvm -cpu host -smp 4 -m 8G \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$work/vars.fd" \
    -drive file="$work/disk.qcow2",if=virtio,discard=unmap \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 -device virtio-rng-pci -vga std -display none \
    -serial "file:$out/$1-serial.log" -monitor "unix:$work/monitor,server,nowait" "${@:2}" &
  vm=$!
}
shot() {
  echo "screendump $work/shot.ppm" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null 2>&1 || return 0
  sleep 1
  pnmtopng "$work/shot.ppm" > "$out/$1.png" 2>/dev/null || true
}

echo "Installing"
last_size=
idle=0
restarted=
start_vm install -drive file="$iso",media=cdrom,readonly=on -drive file="$work/answers.img",format=raw,if=virtio
for minute in $(seq -w 1 40); do
  # The installer restarts the machine at the end. The firmware then names what it starts, a second time.
  for _ in $(seq 60); do
    sleep 1
    starts=$(grep -ac 'BdsDxe: starting' "$out/install-serial.log" || true)
    if ((starts >= 2)); then restarted=yes; break 2; fi
    kill -0 "$vm" 2>/dev/null || break 2
  done
  shot "install-$minute"
  # Give up early if nothing has been written to the disk for 8 minutes.
  size=$(du -k "$work/disk.qcow2" | cut -f1)
  if [[ $size == "$last_size" ]]; then
    idle=$((idle + 1))
    if ((idle >= 8)); then
      echo "Stuck: nothing written to the disk for $idle minutes (${size} KB so far). See install-$minute.png" >&2
      exit 1
    fi
  else
    idle=0
    last_size=$size
  fi
done
if [[ -z $restarted ]]; then
  echo "The machine didn't restart by itself within 40 minutes, or turned itself off" >&2
  exit 1
fi
echo "The installer restarted the machine after about $((10#$minute)) minutes"
next=$(grep -a 'BdsDxe: starting' "$out/install-serial.log" | tail -1 | tr -d '\r')
echo "It then started: $next"
# Stop at the boot menu, take the installer out, and start again.
kill "$vm"
wait "$vm" || true
qemu-img info "$work/disk.qcow2" | grep 'disk size'

echo "Starting the installed system"
sshd_on=$(printf '[Unit]\nWants=sshd.service\n' | base64 -w0)
start_vm boot \
  -smbios "type=11,value=io.systemd.credential.binary:ssh.authorized_keys.root=$(base64 -w0 < "$work/key.pub")" \
  -smbios "type=11,value=io.systemd.credential.binary:systemd.unit-dropin.multi-user.target=$sshd_on"
# On its first start, Bazzite's hardware setup saves some start-up settings and restarts the machine. So wait until
# it has finished starting, and is still on that same start 20 seconds later.
settled=
for step in $(seq -w 1 48); do
  sleep 15
  kill -0 "$vm" 2>/dev/null || { echo "The installed system turned itself off" >&2; exit 1; }
  shot "boot-$step"
  now=$(guest 'case $(systemctl is-system-running) in running | degraded) cat /proc/sys/kernel/random/boot_id ;; esac' 2>/dev/null) || true
  [[ -n $now && $now == "$settled" ]] && break
  settled=$now
done
[[ -n $settled && $now == "$settled" ]] || { echo "The installed system didn't finish starting within 12 minutes" >&2; exit 1; }
echo "Starts so far: $(guest 'journalctl --list-boots --no-pager -q | wc -l')" | tee -a "$out/results.txt"
sleep 30
shot signed-out

guest 'for c in "getenforce" "sestatus" "cat /proc/cmdline" "rpm-ostree kargs" "cat /etc/selinux/config" \
    "cat /usr/lib/os-release" "bootc status" "ls -Z /etc/shadow /etc/passwd /usr/bin/bash" \
    "systemctl --failed --no-pager" "cat /var/log/orrery-labels.log" "restorecon -Rnv /etc" "ps -eZ"; do echo "### $c"; $c 2>&1; echo; done
  echo "### Bazzite services, all starts"
  journalctl --no-pager -u bazzite-hardware-setup -u greenboot-healthcheck
  echo "### denials"; journalctl -b --no-pager | grep -i "avc:.*denied"' > "$out/installed-system.txt" || true

check "After the installer, the disk starts and not the installer again" grep -qv 'DVD-ROM' <<< "$next"
guest 'cat /var/log/anaconda/anaconda.log' > "$out/anaconda.log" || true
guest 'cat /var/log/anaconda/journal.log' > "$out/installer-journal.log" || true
check "The installer showed how much had downloaded" grep -qE 'downloaded [0-9.]+ of about [0-9.]+ GB' "$out/installer-journal.log"
check "The installer's console no longer says the system is starting" grep -q 'Finished systemd-user-sessions.service' "$out/installer-journal.log"
image=$(guest bootc status --json | jq -r .status.booted.image.image.image)
echo "Installed image: $image" | tee -a "$out/results.txt"
check "It runs and follows known-good" [ "$image" = ghcr.io/vhizi/orrery:known-good ]
check "It calls itself Orrery" guest 'grep -qx "PRETTY_NAME=\"Orrery\"" /usr/lib/os-release'
check "SELinux is enforcing" guest '[ "$(getenforce)" = Enforcing ]'
check "SELinux is set to enforcing in its settings" guest 'grep -qx "SELINUX=enforcing" /etc/selinux/config'
check "This start has no argument that weakens SELinux" guest '! grep -Eq "(^| )(enforcing|selinux)=0( |$)" /proc/cmdline'
check "No saved argument weakens SELinux" guest 'k=$(rpm-ostree kargs) && ! grep -Eq "(^| )(enforcing|selinux)=0( |$)" <<< "$k"'
check "Account files have their proper SELinux labels" \
  guest 'matchpathcon -V /etc/passwd /etc/shadow /etc/group /etc/gshadow /etc/.pwd.lock /var/home/tester'
check "rpm-ostree runs" guest 'rpm-ostree status >/dev/null'
# ran_ok name   The service was really started on this start, and ended without an error.
ran_ok() {
  guest "[ \"\$(systemctl show -P Result $1)\" = success ] && [ \"\$(systemctl show -P ExecMainStartTimestampMonotonic $1)\" -gt 0 ] \
    && [ \"\$(systemctl show -P ExecMainStatus $1)\" = 0 ]"
}
check "Bazzite's hardware setup ran without errors" ran_ok bazzite-hardware-setup.service
check "Bazzite's hardware setup finished its work" \
  guest '[ "$(cat /etc/bazzite/hws_version)" = "$(sed -n "s/^HWS_VER=//p" /usr/libexec/bazzite-hardware-setup)" ]'
check "The start-up health check ran without errors" ran_ok greenboot-healthcheck.service
echo "Failed services: $(guest 'systemctl --failed --no-legend --plain' | cut -d' ' -f1 | xargs)" | tee -a "$out/results.txt"

# Sign in as the test account from test.ks.
password=orrery-test
for ((p = 0; p < ${#password}; p++)); do
  key=${password:p:1}
  [[ $key == - ]] && key=minus
  echo "sendkey $key" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null
  sleep 0.2
done
echo "sendkey ret" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null
sleep 60
shot signed-in
check "The desktop starts after signing in" guest 'pgrep -u tester plasmashell >/dev/null'
exit "$failed"
