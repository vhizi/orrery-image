#!/bin/bash
# What the base starts by itself that Orrery doesn't want. Bazzite does the same three things.
set -ouex pipefail

# Re-applies the options for / from /etc/fstab, and installs made by Anaconda have a line for it. Here / is a read-only
# composefs overlay, which refuses, so the service failed on every start.
systemctl mask systemd-remount-fs.service

# KDE's own first run and Welcome Center. Orrery will have its own first run.
for package in plasma-setup plasma-welcome plasma-welcome-fedora; do
  if rpm -q "$package"; then dnf5 -y remove --no-autoremove "$package"; fi
done
for package in plasma-setup plasma-welcome plasma-welcome-fedora; do
  if rpm -q "$package"; then exit 1; fi
done
# Nothing else may have gone with them.
rpm -q plasma-desktop plasma-workspace kwin
systemctl cat display-manager.service > /dev/null
