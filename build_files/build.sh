#!/bin/bash

set -ouex pipefail

# Copy the contents of system_files/ of the git repo to /
cp -avf "/ctx/system_files"/. /

# The system's name. PRETTY_NAME names the boot menu entries, NAME is what KDE shows, and DEFAULT_HOSTNAME is the
# computer's name until someone picks one. The links are where KDE sends people for help, so they shouldn't point
# at the base image's makers. ID, ID_LIKE and CPE_NAME stay as the base set them, because other tools read them.
os_release=/usr/lib/os-release
home=https://github.com/vhizi/orrery-image
for field in 'NAME="Orrery"' 'PRETTY_NAME="Orrery"' 'DEFAULT_HOSTNAME="orrery"' "HOME_URL=\"$home\"" \
  "DOCUMENTATION_URL=\"$home\"" "SUPPORT_URL=\"$home/issues\"" "BUG_REPORT_URL=\"$home/issues\""; do
  sed -i "/^${field%%=*}=/d" "$os_release"
  echo "$field" >> "$os_release"
done
# Fail the build if the base's name is still showing anywhere but those ID fields.
if grep -vE '^(ID|ID_LIKE|CPE_NAME)=' "$os_release" | grep -iE 'fedora[ -]remix|remix-preview'; then
  echo "The base image's name is still showing" >&2
  exit 1
fi

# Only accept Orrery updates signed with our key. The base image's own rules are kept.
# registries.d/orrery.yaml in system_files tells the system where to find the signatures.
install -Dm644 /ctx/cosign.pub /etc/pki/containers/orrery.pub
policy=/etc/containers/policy.json
jq '.transports.docker["ghcr.io/vhizi/orrery"] = [{
      "type": "sigstoreSigned",
      "keyPath": "/etc/pki/containers/orrery.pub",
      "signedIdentity": {"type": "matchRepository"}
    }]' "$policy" > /tmp/policy.json
install -m644 /tmp/policy.json "$policy"

/ctx/gaming.sh
/ctx/hardware.sh
/ctx/desktop.sh
/ctx/boot-health.sh
/ctx/branding.sh
