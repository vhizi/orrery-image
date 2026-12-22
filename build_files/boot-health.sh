#!/bin/bash
# Updates that don't start are undone: greenboot (docs/borrowed.md in the orrery repository) plus our own checks.
set -ouex pipefail

rpm -q greenboot || dnf5 -y install --setopt=install_weak_deps=False greenboot
# Its default checks need the internet, and being offline must never undo an update.
if rpm -q greenboot-default-health-checks; then exit 1; fi
[[ $(find /usr/lib/greenboot /etc/greenboot -name '*dns*' -o -name '*watchdog*' -o -name '*update_platforms*') == "" ]]
grep -q boot_counter /usr/lib/bootupd/grub2-static/configs.d/08_greenboot.cfg

systemctl enable greenboot-healthcheck.service greenboot-set-rollback-trigger.service rpm-ostreed-automatic.timer

# Ours are linked in /usr, so nothing on the machine can switch them off by accident.
cd /usr/lib/systemd
link() { mkdir -p "$1.wants" && ln -sf "../$2" "$1.wants/$2"; }
(cd system && link sysinit.target orrery-boot-deadline.timer && link multi-user.target orrery-boot-settle.service \
  && link multi-user.target orrery-update-trial.service)
(cd user && link graphical-session.target orrery-boot-report.service)
systemd-analyze verify --man=no system/orrery-*.service system/orrery-*.timer
