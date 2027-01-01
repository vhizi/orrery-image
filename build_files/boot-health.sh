#!/bin/bash
# Updates that don't start are undone: greenboot (docs/borrowed.md in the orrery repository) plus our own checks.
set -ouex pipefail

rpm -q greenboot || /ctx/packages.sh -y install --setopt=install_weak_deps=False greenboot
# Shows the "Restart" button after a failed start.
command -v notify-send || /ctx/packages.sh -y install --setopt=install_weak_deps=False libnotify
# greenboot's default checks need the internet, and being offline must never undo an update.
if rpm -q greenboot-default-health-checks; then exit 1; fi
[[ $(find /usr/lib/greenboot /etc/greenboot -name '*dns*' -o -name '*watchdog*' -o -name '*update_platforms*') == "" ]]
grep -q boot_counter /usr/lib/bootupd/grub2-static/configs.d/08_greenboot.cfg

systemctl enable greenboot-healthcheck.service greenboot-set-rollback-trigger.service

# One automatic updater: bootc's. The base switches on rpm-ostree's as well, and only one can work at a time, so the other, or
# someone typing "bootc upgrade", would sit waiting for it.
systemctl disable rpm-ostreed-automatic.timer
systemctl mask rpm-ostreed-automatic.timer rpm-ostreed-automatic.service
systemctl enable bootc-fetch-apply-updates.timer

# When /boot isn't a partition of its own, systemd adds an automatic mount there for the EFI partition, which unmounts
# when nobody uses it for a while. That stops everything that needs /boot, so an update could silently never be installed
# and our count could run at the wrong time. Orrery's /boot is always mounted, so switch that off. One set in fstab wins.
ln -sf /dev/null /usr/lib/systemd/system/boot.automount

# Fedora marks every start as good once someone has been signed in for 2 minutes. The boot menu would then neither count a
# failed start nor go back from it. Only greenboot may say a start was good.
mkdir -p /etc/systemd/user
ln -sf /dev/null /etc/systemd/user/grub-boot-success.timer

# Ours are linked in /usr, so nothing on the machine can switch them off by accident.
cd /usr/lib/systemd
link() { mkdir -p "$1.wants" && ln -sf "../$2" "$1.wants/$2"; }
(cd system && link sysinit.target orrery-boot-deadline.timer && link sysinit.target orrery-boot-announce.service \
  && link multi-user.target orrery-boot-settle.service \
  && link multi-user.target orrery-update-trial.service && link multi-user.target orrery-start-options.service)
(cd user && link graphical-session.target orrery-boot-report.service)
systemd-analyze verify --man=no system/orrery-*.service system/orrery-*.timer system/bootc-fetch-apply-updates.timer
