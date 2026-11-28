#!/bin/bash
# Snapshot / restore your Plasma look (theme, fonts, panels, cursor, sounds, SDDM).
#   rollback.sh snapshot   save current settings to ~/.AeroShell/snapshot
#   rollback.sh restore    put them back (log out and back in afterwards)

SNAP="$HOME/.AeroShell/snapshot"

USER_FILES=(
    kdeglobals kwinrc kwinrulesrc kcminputrc kcmfonts plasmarc plasmashellrc
    plasma-org.kde.plasma.desktop-appletsrc ksplashrc kscreenlockerrc klaunchrc
    breezerc plasmanotifyrc
    Kvantum/kvantum.kvconfig gtk-3.0/settings.ini gtk-4.0/settings.ini
    xsettingsd/xsettingsd.conf kdedefaults vistathemeplasmarc
)
SYSTEM_FILES=(/etc/sddm.conf /etc/sddm.conf.d)

case "$1" in
snapshot)
    if [ -d "$SNAP" ]; then
        read -rp "A snapshot already exists ($(cat "$SNAP/date")). Overwrite? [y/N] " a
        [[ "$a" == [yY] ]] || exit 1
        rm -rf -- "$SNAP"
    fi
    mkdir -p "$SNAP/config" "$SNAP/system"
    : > "$SNAP/missing"
    for f in "${USER_FILES[@]}"; do
        if [ -e "$HOME/.config/$f" ]; then
            mkdir -p "$SNAP/config/$(dirname "$f")"
            cp -aL "$HOME/.config/$f" "$SNAP/config/$f"   # -L: copy the content, not a ~/dotfiles symlink
        else
            echo "$f" >> "$SNAP/missing"   # didn't exist: delete on restore
        fi
    done
    for f in "${SYSTEM_FILES[@]}"; do
        [ -e "$f" ] && cp -a "$f" "$SNAP/system/"
    done
    date > "$SNAP/date"
    echo "Snapshot saved to $SNAP"
    ;;
restore)
    [ -d "$SNAP" ] || { echo "No snapshot at $SNAP"; exit 1; }
    echo "Restoring snapshot from $(cat "$SNAP/date")"
    # plasmashell rewrites its config on exit, so stop it before copying
    systemctl --user stop plasma-plasmashell.service 2>/dev/null
    while read -r f; do
        [ -n "$f" ] && rm -rf -- "$HOME/.config/$f"
    done < "$SNAP/missing"
    for f in "${USER_FILES[@]}"; do
        if [ -e "$SNAP/config/$f" ]; then
            rm -rf -- "$HOME/.config/$f"
            mkdir -p "$HOME/.config/$(dirname "$f")"
            cp -a "$SNAP/config/$f" "$HOME/.config/$f"
        fi
    done
    if [ -n "$(ls -A "$SNAP/system")" ]; then
        echo "Restoring SDDM config (needs sudo)"
        [ -d "$SNAP/system/sddm.conf.d" ] && sudo rm -rf /etc/sddm.conf.d
        sudo cp -a "$SNAP/system/." /etc/
    fi
    rm -rf "$HOME/.cache/plasma"* "$HOME/.cache/ksycoca6"*
    systemctl --user start plasma-plasmashell.service 2>/dev/null
    qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null
    echo "Done. Log out and back in to apply everything."
    echo "The restored files replaced their ~/dotfiles links (the repo still has the Aero versions)."
    echo "To go back to Aero: delete those files, then: cd ~/dotfiles && stow -R ."
    ;;
*)
    echo "Usage: $0 snapshot|restore"
    exit 1
    ;;
esac
