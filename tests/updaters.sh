# Runs inside the machine being tested. Prints every timer that installs system updates by itself, whatever it's called.
for timer in $({ systemctl list-unit-files --type=timer --state=enabled,enabled-runtime --plain --no-legend; systemctl list-units --type=timer --plain --no-legend; } | cut -d' ' -f1 | sort -u); do
  if systemctl show -P ExecStart "$(systemctl show -P Unit "$timer")" | grep -qE 'bootc (upgrade|update|switch)|rpm-ostree (upgrade|update|rebase)|uupd|topgrade|ublue-update'; then echo "$timer"; fi
done | xargs
