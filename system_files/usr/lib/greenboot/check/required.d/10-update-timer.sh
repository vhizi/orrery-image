#!/usr/bin/bash
# If updates were off, a bad update could stop every later fix from arriving.
timer=rpm-ostreed-automatic.timer
if systemctl is-enabled "$timer" && systemctl is-active "$timer"; then exit 0; fi
echo "The automatic update timer is off." | tee /run/orrery-failed-check
exit 1
