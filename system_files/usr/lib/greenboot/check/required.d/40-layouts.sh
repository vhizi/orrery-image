#!/usr/bin/bash
# The programs and files the layouts need. Orrery's own shell joins this list when it exists.
for file in /usr/bin/kwin_wayland /usr/bin/plasmashell /usr/share/plasma/shells/org.kde.plasma.desktop/metadata.json; do
  [[ -s $file ]] && continue
  echo "$file is missing." | tee /run/orrery-failed-check
  exit 1
done
