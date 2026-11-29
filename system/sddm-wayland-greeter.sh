#!/bin/sh
# Switch the SDDM greeter between KWin Wayland (on) and Xorg (off), and copy
# your Plasma display settings and cursor theme to the greeter's KWin (sync).
#   sudo sh ~/dotfiles/system/sddm-wayland-greeter.sh on     then reboot
#   sudo sh ~/dotfiles/system/sddm-wayland-greeter.sh sync   after changing display settings or cursor
#   sudo sh ~/dotfiles/system/sddm-wayland-greeter.sh off    back to the X11 greeter, then reboot
# If the greeter ever fails to appear: Ctrl+Alt+F2, log in, run "off", reboot.
set -e
cd "$(dirname "$(readlink -f "$0")")"
CONF=/etc/sddm.conf.d/10-wayland.conf
USER_HOME=$(getent passwd "${SUDO_USER:-$(id -un)}" | cut -d: -f6)
OUTPUTS="$USER_HOME/.config/kwinoutputconfig.json"
INPUT="$USER_HOME/.config/kcminputrc"

[ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }

# The greeter's KWin runs as the sddm user and reads its own kwinoutputconfig.json.
# Giving it the same mode/refresh/bpc as the session means logging in changes
# nothing on the monitor. Same as "Apply Plasma Settings" in System Settings >
# Login Screen.
sync_outputs() {
    if [ -f "$OUTPUTS" ]; then
        install -d -o sddm -g sddm -m 755 /var/lib/sddm/.config
        install -o sddm -g sddm -m 644 "$OUTPUTS" /var/lib/sddm/.config/kwinoutputconfig.json
        echo "Copied $OUTPUTS to the greeter."
    else
        echo "No $OUTPUTS yet (log in to Plasma once), skipped the display sync."
    fi
}

# The greeter's KWin takes its cursor from the sddm user's own kcminputrc, not
# from CursorTheme= in sddm.conf (that only reaches it together with CursorSize=,
# and a stale kcminputrc there had it falling back to Breeze's black cursor).
sync_cursor() {
    theme=$(kreadconfig6 --file "$INPUT" --group Mouse --key cursorTheme 2>/dev/null)
    [ -n "$theme" ] || { echo "No cursor theme in $INPUT, skipped the cursor sync."; return; }
    size=$(kreadconfig6 --file "$INPUT" --group Mouse --key cursorSize --default 24)
    install -d -o sddm -g sddm -m 755 /var/lib/sddm/.config
    kwriteconfig6 --file /var/lib/sddm/.config/kcminputrc --group Mouse --key cursorTheme "$theme"
    kwriteconfig6 --file /var/lib/sddm/.config/kcminputrc --group Mouse --key cursorSize "$size"
    chown sddm:sddm /var/lib/sddm/.config/kcminputrc
    echo "Set the greeter's cursor to $theme ($size px)."
}

case "$1" in
  on)   install -Dm644 etc/sddm.conf.d/10-wayland.conf "$CONF"; sync_outputs; sync_cursor
        echo "Wayland greeter enabled. Reboot to use it." ;;
  sync) sync_outputs; sync_cursor ;;
  off)  rm -f "$CONF"; echo "Back to the X11 greeter. Reboot to apply." ;;
  *)    echo "usage: sudo sh $0 on|sync|off"; exit 1 ;;
esac
