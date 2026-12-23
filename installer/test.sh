#!/usr/bin/env bash
# Installs Orrery from the installer in a throwaway virtual machine, then starts the result.
# Usage: installer/test.sh path/to/installer.iso output-folder
# MODE=fresh (the default): install, check, then switch to bespoke-known-good. MODE=update: install the older
# build in OLD, still following known-good, and let it update. MODE=compression: is the disk compressed, on main and bespoke?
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
mode=${MODE:-fresh}
image=ghcr.io/vhizi/orrery
cp "$here/test.ks" "$work/ks.cfg"
if [[ $mode == update ]]; then
  sed -i "s#--source-imgref registry:$image:known-good#--source-imgref registry:$image:${OLD:?}#" "$work/ks.cfg"
  grep -q "$OLD" "$work/ks.cfg"
fi
mcopy -i "$work/answers.img" "$work/ks.cfg" ::ks.cfg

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
# wait_settled name start-to-ignore
wait_settled() {
  settled=
  for step in $(seq -w 1 48); do
    sleep 15
    kill -0 "$vm" 2>/dev/null || { echo "The installed system turned itself off" >&2; exit 1; }
    shot "$1-$step"
    now=$(guest 'case $(systemctl is-system-running) in running | degraded) cat /proc/sys/kernel/random/boot_id ;; esac' 2>/dev/null) || true
    [[ -n $now && $now != "${2:-}" && $now == "$settled" ]] && return
    settled=$now
  done
  echo "The installed system didn't finish starting within 12 minutes" >&2
  exit 1
}
wait_settled boot
no_failed_units() {
  local units
  units=$(guest 'systemctl --failed --no-legend --plain' | cut -d' ' -f1 | xargs)
  echo "Failed units: ${units:-none}" | tee -a "$out/results.txt"
  [[ -z $units ]]
}

if [[ $mode == compression ]]; then
  # -l, because findmnt otherwise draws /var/home as a branch of /var.
  mounts() { guest 'findmnt -l -t btrfs -no TARGET,OPTIONS'; }
  # Every mount of the disk says so, and there's at least /var and the home folders to look at.
  mounts_say_so() {
    local list
    list=$(mounts)
    echo "$list"
    grep -q '^/var ' <<< "$list" && grep -q '^/var/home ' <<< "$list" && ! grep -qv 'compress=zstd:1' <<< "$list"
  }
  # really_compressed folder   Write 64 MB that compresses well, and ask the disk how it stored every piece of it. The kernel
  # marks compressed pieces "encoded". "btrfs filesystem du" doesn't show compression.
  really_compressed() {
    guest "f=$1/orrery-compression-test; rm -f \$f; yes 'Orrery compression test' | head -c 64M > \$f; sync \$f
      filefrag -v \$f | tail -n +4 | grep -v 'extents\\? found' > /run/pieces; rm \$f
      echo \"$1: \$(grep -c encoded /run/pieces) of \$(wc -l < /run/pieces) pieces are compressed\"
      [ -s /run/pieces ] && ! grep -qv encoded /run/pieces"
  }
  # look name   All of the checks. Sets good=yes if everything is compressed.
  look() {
    good=yes
    { echo "### $1"; mounts; guest 'cat /proc/cmdline; cat /etc/fstab; journalctl -b --no-pager -q -o cat | grep -i "zstd compression"'; } >> "$out/compression.txt" 2>&1 || true
    mounts_say_so > "$out/mounts-now.txt" || good=no
    for folder in /var/lib /var/home/tester; do really_compressed "$folder" | tee -a "$out/results.txt" || good=no; done
  }
  again() { local id; id=$(guest cat /proc/sys/kernel/random/boot_id); guest systemctl reboot || true; wait_settled "$1" "$id"; }
  note() { echo "$*" | tee -a "$out/results.txt"; }
  rootflags() { guest cat /proc/cmdline | tr ' ' '\n' | sed -n 's/^rootflags=//p'; }
  # set_rootflags new name   Changes the start-up option and restarts, so nothing of the old one is left for the next step.
  set_rootflags() {
    local old; old=$(rootflags)
    if [[ $old == "$1" ]]; then return; fi
    guest "rpm-ostree kargs --delete=rootflags=$old --append=rootflags=$1" >> "$out/compression.txt" 2>&1
    again "$2"
  }
  # try_both image   The two proposed ways, each by itself, only in this throwaway machine.
  try_both() {
    note "== [$1] Trying a remount early in the start =="
    guest 'cat > /etc/systemd/system/orrery-try-compress.service <<X
[Unit]
DefaultDependencies=no
RequiresMountsFor=/var
Before=sysinit.target systemd-tmpfiles-setup.service
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/mount -o remount,compress=zstd:1 /var
X
      mkdir -p /etc/systemd/system/sysinit.target.wants
      ln -s ../orrery-try-compress.service /etc/systemd/system/sysinit.target.wants/'
    again "$1-remount"
    look "$1, remount of /var"
    check "[$1, trial] One remount of /var compresses everything" [ "$good" = yes ]
    guest 'systemctl status --no-pager orrery-try-compress; journalctl -b --no-pager -u orrery-try-compress' >> "$out/compression.txt" 2>&1 || true
    check "[$1, trial] /sysroot is still read-only, and /var isn't" \
      guest 'findmnt -no VFS-OPTIONS /sysroot | grep -qw ro && findmnt -no VFS-OPTIONS /var | grep -qw rw'
    check "[$1, trial] The failed units are the same as before" [ "$(guest 'systemctl --failed --no-legend --plain' | cut -d' ' -f1 | xargs)" = "$failed_before" ]
    guest 'rm /etc/systemd/system/orrery-try-compress.service /etc/systemd/system/sysinit.target.wants/orrery-try-compress.service'

    note "== [$1] Trying it in the start-up options instead =="
    flags=$(rootflags)
    set_rootflags "$flags,compress=zstd:1" "$1-options"
    look "$1, start-up options"
    check "[$1, trial] The start-up options compress everything" [ "$good" = yes ]
    check "[$1, trial] With one rootflags, holding both settings" \
      [ "$(guest cat /proc/cmdline | tr ' ' '\n' | grep '^rootflags=')" = "rootflags=$flags,compress=zstd:1" ]
    set_rootflags "$flags" "$1-options-off"
    check "[$1] The trial's option is gone again" [ "$(rootflags)" = "$flags" ]
  }
  for now_on in main bespoke; do
    if [[ $now_on == bespoke ]]; then
      guest "bootc switch --enforce-container-sigpolicy $image:bespoke-known-good" > "$out/switch.txt" 2>&1
      again bespoke
      # KDE's first run may still be in this version. It would hold up nothing here, but nothing needs it either.
      check "bespoke is running" [ "$(guest bootc status --json | jq -r .status.booted.image.image.image)" = "$image:bespoke-known-good" ]
    fi
    # Every machine installed so far has no compression in its start-up options. Start from exactly that.
    set_rootflags "$(rootflags | sed 's/,compress[^,]*//g')" "$now_on-existing"
    note "== $now_on, as it's published =="
    look "$now_on, as published"
    check "[$now_on] findmnt shows compress=zstd:1 on every btrfs mount, and new files are really compressed" [ "$good" = yes ]
    failed_before=$(guest 'systemctl --failed --no-legend --plain' | cut -d' ' -f1 | xargs)
    if [[ $good == no ]]; then
      # Without this, a trial could pass because something else had already turned it on.
      check "[$now_on] Compression is really off before the trials" guest '! findmnt -l -t btrfs -no OPTIONS | grep -q compress'
      try_both "$now_on"
    fi
  done
  exit "$failed"
fi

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
follows=$(guest bootc status --json | jq -r .status.booted.image.image.image)
echo "Installed image: $follows" | tee -a "$out/results.txt"
check "It runs and follows known-good" [ "$follows" = "$image:known-good" ]

# Signatures. Every start so far is in this list, the very first one included.
guest 'rpm-ostree status; bootc status --json; cat /etc/containers/policy.json; bootc --version' > "$out/signed.txt" 2>&1 || true
# all_signed   Every installed version, not just the running one, is the signed kind.
all_signed() {
  local list
  list=$(guest rpm-ostree status --json | jq -r '.deployments[]."container-image-reference"')
  echo "Addresses: $(xargs <<< "$list")" | tee -a "$out/results.txt"
  [[ -n $list ]] && ! grep -qv '^ostree-image-signed:' <<< "$list"
}
check "It's ostree-image-signed from its first start" all_signed
check "bootc says the same" [ "$(guest bootc status --json | jq -r '.status.booted.image.image.signature')" = containerPolicy ]
check "The rules still have the base's catch-all, so this is the policy as it is" \
  guest "jq -e '.default[0].type == \"reject\" and .transports.docker[\"\"][0].type == \"insecureAcceptAnything\"
    and .transports.docker[\"$image\"][0].type == \"sigstoreSigned\"' /etc/containers/policy.json"
check "bootc can look for updates" guest 'bootc upgrade --check'
check "rpm-ostree can look for updates" guest 'rpm-ostree upgrade --check || [ $? = 77 ]' # 77 means there's nothing newer
# Somebody else's key: everything that fetches must now refuse, because of the signature.
wrong=$(openssl ecparam -name prime256v1 -genkey -noout | openssl ec -pubout 2>/dev/null | base64 -w0)
guest "cp -a /etc/pki/containers/orrery.pub /root/orrery.pub && echo $wrong | base64 -d > /etc/pki/containers/orrery.pub"
refused() {
  if guest "$1" > "$out/refused.txt" 2>&1; then return 1; fi
  tail -1 "$out/refused.txt" | cut -c1-300 | tee -a "$out/results.txt"
  grep -qE 'signature verification failed|signature was required' "$out/refused.txt"
}
check "With a wrong key, bootc refuses to update" refused 'bootc upgrade'
check "With a wrong key, rpm-ostree refuses too" refused 'rpm-ostree upgrade'
check "With a wrong key, switching is refused" refused "bootc switch --enforce-container-sigpolicy $image:bespoke-known-good"
check "Nothing was installed by any of those" [ "$(guest bootc status --json | jq -r '.status.staged')" = null ]
guest 'cat /root/orrery.pub > /etc/pki/containers/orrery.pub'

if [[ $mode == update ]]; then
  old=$(guest bootc status --json | jq -r .status.booted.image.imageDigest)
  new=$(skopeo inspect --format '{{.Digest}}' "docker://$image:known-good")
  check "It starts out on an older build" [ "$old" != "$new" ]
  check "It updates" guest 'bootc upgrade' > "$out/upgrade.txt" 2>&1
  tail -1 "$out/results.txt"
  id=$(guest cat /proc/sys/kernel/random/boot_id)
  guest systemctl reboot || true
  wait_settled updated "$id"
  check "After restarting it runs the newer build" [ "$(guest bootc status --json | jq -r .status.booted.image.imageDigest)" = "$new" ]
  check "And everything is still the signed kind" all_signed
  exit "$failed"
fi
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
sign_in() {
  local password=orrery-test
  for ((p = 0; p < ${#password}; p++)); do
    key=${password:p:1}
    [[ $key == - ]] && key=minus
    echo "sendkey $key" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null
    sleep 0.2
  done
  echo "sendkey ret" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null
  sleep 60
}
sign_in
shot signed-in
check "The desktop starts after signing in" guest 'pgrep -u tester plasmashell >/dev/null'

# What starts by itself, and the boot menu, on a normal start.
# restart_watching name   Restart, photographing the first 40 seconds closely enough to catch a menu that shows for a second.
restart_watching() {
  local id n
  id=$(guest cat /proc/sys/kernel/random/boot_id)
  guest systemctl reboot || true
  mkdir -p "$out/$1"
  for n in $(seq -w 1 100); do
    echo "screendump $work/shot.ppm" | socat - "UNIX-CONNECT:$work/monitor" >/dev/null 2>&1 || true
    sleep 0.3
    pnmtopng "$work/shot.ppm" > "$out/$1/$n.png" 2>/dev/null || true
  done
  wait_settled "$1" "$id"
}
guest 'cat /boot/grub2/grub.cfg; echo "### grubenv"; grub2-editenv /boot/grub2/grubenv list; echo "### fstab"; cat /etc/fstab; echo "### mounts"; findmnt -A' \
  > "$out/boot-and-mounts.txt" 2>&1 || true

echo "== From this install to bespoke-known-good =="
check "It switches to bespoke" guest "bootc switch --enforce-container-sigpolicy $image:bespoke-known-good" > "$out/switch.txt" 2>&1
tail -1 "$out/results.txt"
restart_watching bespoke
guest 'systemctl --failed --no-pager; systemctl status --no-pager systemd-remount-fs plasma-setup; cat /etc/fstab; findmnt -A; ls -l /etc/plasma-setup-done; ls /etc/*.conf.d; journalctl -b --no-pager' \
  > "$out/bespoke.txt" 2>&1 || true
check "[bespoke] It's running" [ "$(guest bootc status --json | jq -r .status.booted.image.image.image)" = "$image:bespoke-known-good" ]
check "[bespoke] Everything is still the signed kind" all_signed
check "[bespoke] No failed units" no_failed_units
check "[bespoke] KDE's own first run didn't start" guest '! journalctl -b --no-pager -q -o cat | grep -q "Plasma Setup Boot Utility started"'
shot bespoke-first-screen
# If it did start, finish it by hand, so the rest can still be checked.
if ! guest 'test -e /etc/plasma-setup-done || ! test -e /usr/lib/systemd/system/plasma-setup.service'; then
  guest 'touch /etc/plasma-setup-done; rm -f /etc/plasmalogin.conf.d/99-plasma-setup.conf /etc/sddm.conf.d/99-plasma-setup.conf'
fi
restart_watching bespoke-again
check "[bespoke] greenboot marked this start as good, with nobody signed in" \
  guest '! loginctl list-sessions --no-legend | grep -q tester && grub2-editenv /boot/grub2/grubenv list | grep -qx boot_success=1'
check "[bespoke] No failed units on the next start either" no_failed_units
sign_in
shot bespoke-signed-in
check "[bespoke] The desktop starts after signing in" guest 'pgrep -u tester plasmashell >/dev/null'
check "[bespoke] KDE's Welcome Center doesn't open" guest '! pgrep -u tester -f plasma-welcome'
exit "$failed"
