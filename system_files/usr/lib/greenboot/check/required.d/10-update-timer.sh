#!/usr/bin/bash
# If updates were off, a bad update could stop every later fix from arriving.
# Timers start on their own schedule, sometimes just after this check, so give it 30 seconds.
timer=rpm-ostreed-automatic.timer
for _ in $(seq 30); do
  if systemctl is-enabled --quiet "$timer" && systemctl is-active --quiet "$timer"; then exit 0; fi
  sleep 1
done
echo "The automatic update timer is off." | tee /run/orrery-failed-check
exit 1
