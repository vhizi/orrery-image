#!/bin/bash
# The gaming pieces we've agreed to borrow (docs/borrowed.md in the orrery repository) and our own settings.
set -ouex pipefail

# On the Bazzite fallback these are already there, from Bazzite's own sources, so leave them alone.
if ! rpm -q steam; then
  # RPM Fusion supplies Steam only, and is switched off again below.
  # This package decides which keys and servers RPM Fusion's other packages come from, so check it's signed with their
  # key before installing it. The key is in our repository, with its fingerprint: 79BDB88F9BBF73910FD4095B6A2AF96194843C65
  # The check uses a key list of its own, so no other key the system trusts will do, and it must have a signature.
  release=/tmp/rpmfusion-nonfree-release.rpm
  curl -fsSL --retry 5 --retry-connrefused --connect-timeout 30 -o "$release" \
    "https://download1.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm"
  keys=$(mktemp -d)
  rpmkeys --dbpath "$keys" --import /ctx/keys/rpmfusion-nonfree-2020.asc
  rpmkeys --dbpath "$keys" --define '_pkgverify_level signature' -K -v "$release"
  /ctx/packages.sh -y install "$release"
  rm -r "$keys" "$release"

  # Steam needs 32-bit graphics drivers of exactly the same version as the 64-bit ones in the base. mesa32.sh has already
  # fetched them and checked their signatures. If the drivers ever gain another part, this stops, so it's added there too.
  mesa=$(rpm -q --qf '%{VERSION}-%{RELEASE}' mesa-dri-drivers)
  /ctx/packages.sh -y install /ctx/mesa32/mesa-*-"$mesa".i686.rpm
  diff <(cd /ctx/mesa32 && printf '%s\n' *.rpm | sort) \
    <(rpm -qa --qf '%{ARCH} %{SOURCERPM} %{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}.rpm\n' 'mesa-*' | sed -n "s/^i686 mesa-$mesa.src.rpm //p" | sort)

  /ctx/packages.sh -y install --setopt=install_weak_deps=False \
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
