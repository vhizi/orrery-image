#!/bin/bash
# Hardware error logging: rasdaemon (docs/borrowed.md in the orrery repository) in place of mcelog.
set -ouex pipefail

rpm -q rasdaemon || /ctx/packages.sh -y install --setopt=install_weak_deps=False rasdaemon

# The preset file in system_files keeps these choices on a machine's first start too.
if [[ -e /usr/lib/systemd/system/mcelog.service ]]; then
  systemctl disable mcelog.service
  [[ $(systemctl is-enabled mcelog.service || true) == disabled ]]
fi
systemctl enable rasdaemon.service
systemctl is-enabled rasdaemon.service
