#!/usr/bin/bash
# If updates were off, a bad update could stop every later fix from arriving.
# Being offline must never undo an update, and a timer may be made to wait for the internet. So one that's waiting its turn is as good as a running one. It gets a minute to become either.
timer=bootc-fetch-apply-updates.timer
for _ in $(seq 60); do
  if systemctl is-enabled --quiet "$timer"; then
    if systemctl is-active --quiet "$timer"; then exit 0; fi
    if [[ $(systemctl show -P Job "$timer") =~ ^[1-9] ]]; then echo "The update timer is waiting to start."; exit 0; fi
  fi
  sleep 1
done
echo "The automatic update timer is off." | tee /run/orrery-failed-check
exit 1
