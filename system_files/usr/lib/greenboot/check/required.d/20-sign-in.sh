#!/usr/bin/bash
# The graphical sign-in service must start within a minute, and still be running 3 seconds later.
for _ in $(seq 60); do
  if systemctl is-active --quiet display-manager.service; then
    sleep 3
    systemctl is-active --quiet display-manager.service && exit 0
  fi
  sleep 1
done
echo "The sign-in screen didn't start." | tee /run/orrery-failed-check
exit 1
