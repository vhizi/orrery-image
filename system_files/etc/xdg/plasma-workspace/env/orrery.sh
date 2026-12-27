# Orrery's defaults for KDE come before the system's, so no file that belongs to a package has to change. A user's own
# choices still win.
export XDG_CONFIG_DIRS="/usr/share/orrery/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"
