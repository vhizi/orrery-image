#!/usr/bin/bash
# Each file in this folder is named after an Orrery service that must be running, such as "example.service".
# Add one in the same change as the service. Services that depend on hardware or the internet don't belong here.
# Each gets a minute, because a check that fails on something slow would undo a good update.
shopt -s nullglob
for file in /usr/lib/orrery/required-services.d/*.service; do
  service=${file##*/}
  for _ in $(seq 60); do
    systemctl is-active --quiet "$service" && continue 2
    sleep 1
  done
  echo "$service isn't running." | tee /run/orrery-failed-check
  exit 1
done
