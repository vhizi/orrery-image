# Orrery's terminal banner. "orrery-motd off" hides it for one person. The line below also tells the base image's own banner
# (user-motd.sh, which comes after this) that a banner has been shown.
case $- in
  *i*)
    if [ -z "$USERMOTDSOURCED" ]; then
      USERMOTDSOURCED=Y
      [ -e "${XDG_CONFIG_HOME:-$HOME/.config}/orrery/no-motd" ] || /usr/bin/orrery-motd
    fi ;;
esac
