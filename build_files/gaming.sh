#!/bin/bash
# The gaming pieces we've agreed to borrow (docs/borrowed.md in the orrery repository) and our own settings.
set -ouex pipefail

# On the Bazzite fallback these are already there, from Bazzite's own sources, so leave them alone.
if ! rpm -q steam; then
  # RPM Fusion supplies Steam only, and is switched off again below.
  dnf5 -y install "https://download1.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm"

  # Steam needs 32-bit graphics drivers of exactly the same version as the 64-bit ones in the base.
  mesa=$(rpm -q --qf '%{VERSION}-%{RELEASE}' mesa-dri-drivers)
  dnf5 -y install --enable-repo=fedora-multimedia \
    "mesa-dri-drivers-${mesa}.i686" \
    "mesa-vulkan-drivers-${mesa}.i686" \
    "mesa-libGL-${mesa}.i686" \
    "mesa-libEGL-${mesa}.i686"

  dnf5 -y install --setopt=install_weak_deps=False \
    steam steam-devices mangohud.x86_64 mangohud.i686

  dnf5 config-manager setopt 'rpmfusion-nonfree*.enabled=0'
fi

# Fail the build if a borrowed piece is missing, or the 32- and 64-bit graphics drivers differ.
rpm -q steam mangohud.x86_64 mangohud.i686 || rpm -q steam terra-mangohud.x86_64 terra-mangohud.i686
for package in mesa-dri-drivers mesa-vulkan-drivers; do
  [[ $(rpm -q --qf '%{VERSION}-%{RELEASE}\n' "$package" | sort -u | wc -l) -eq 1 ]]
  [[ $(rpm -q "$package" | wc -l) -eq 2 ]]
done

# The base's kernel must have the thread-syncing module that modules-load.d asks for.
find /usr/lib/modules -name 'ntsync.ko*' | grep -q .

dnf5 clean all
