#!/bin/bash

set -ouex pipefail

# Copy the contents of system_files/ of the git repo to /
cp -avf "/ctx/system_files"/. /

# Boot menu entries take their name from PRETTY_NAME, so this tells Orrery apart from Bazzite.
# ID and the other fields stay as the base image set them, because other tools read them.
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="Orrery"/' /usr/lib/os-release
grep -qx 'PRETTY_NAME="Orrery"' /usr/lib/os-release

# Nothing else is added yet. Orrery's own packages and files go here later.
