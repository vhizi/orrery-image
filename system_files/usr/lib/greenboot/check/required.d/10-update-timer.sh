#!/usr/bin/bash
# If updates were off, a bad update could stop every later fix from arriving.
# The timer waits for the internet before it starts, and being offline must never undo an update. So a timer that's
# waiting its turn is as good as a running one. It gets a minute to become either.
timer=rpm-ostreed-automatic.timer
for _ in $(seq 60); do
  if systemctl is-enabled --quiet "$timer"; then
    if systemctl is-active --quiet "$timer"; then exit 0; fi
    if [[ $(systemctl show -P Job "$timer") =~ ^[1-9] ]]; then echo "The update timer is waiting to start."; exit 0; fi
  fi
  sleep 1
done
echo "The automatic update timer is off." | tee /run/orrery-failed-check
exit 1
