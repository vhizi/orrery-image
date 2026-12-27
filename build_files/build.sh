#!/bin/bash

set -ouex pipefail

# Copy the contents of system_files/ of the git repo to /
cp -avf "/ctx/system_files"/. /

# Boot menu entries take their name from PRETTY_NAME, so this tells Orrery apart from Bazzite.
# ID and the other fields stay as the base image set them, because other tools read them.
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="Orrery"/' /usr/lib/os-release
grep -qx 'PRETTY_NAME="Orrery"' /usr/lib/os-release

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

# Orrery's look: start-up, sign-in, themes, lock screen, cursors, sounds, fonts and terminal banner
/ctx/branding.sh
