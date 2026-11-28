#!/bin/bash
# Link these dotfiles into ~ with GNU Stow, and optionally put the system files
# (outside ~) in place.
#   ./install.sh            stow into ~ (dry run first; stops on conflicts)
#   ./install.sh --system   also install system/etc/* with sudo and enable the
#                           orb-fix user service
set -e
cd "$(dirname "$(readlink -f "$0")")"

command -v stow >/dev/null || { echo "Install stow first: sudo pacman -S stow"; exit 1; }

if ! stow -n . 2>/tmp/stow-check.$$; then
    cat /tmp/stow-check.$$; rm -f /tmp/stow-check.$$
    echo
    echo "Stow found existing files in the way (listed above). Back them up or delete"
    echo "them, then run this again."
    exit 1
fi
rm -f /tmp/stow-check.$$
stow -v .
echo "Linked into $HOME"

[ "$1" = "--system" ] || exit 0

sudo -v
# Pacman hold on Plasma/Qt until ~/.AeroShell/update.sh lifts it
sudo install -Dm644 system/etc/pacman.d/aeroshell-hold.conf /etc/pacman.d/aeroshell-hold.conf
if ! grep -q '^Include = /etc/pacman.d/aeroshell-hold.conf' /etc/pacman.conf; then
    sudo cp /etc/pacman.conf /etc/pacman.conf.pre-aeroshell
    # must sit in [options], i.e. before the first repo section
    sudo sed -i '0,/^\[core\]/s||Include = /etc/pacman.d/aeroshell-hold.conf\n\n[core]|' /etc/pacman.conf
    echo "Added the Plasma/Qt hold to /etc/pacman.conf (backup: /etc/pacman.conf.pre-aeroshell)"
fi
# SDDM: Vista login theme, cursor, font
sudo install -Dm644 system/etc/sddm.conf.d/kde_settings.conf /etc/sddm.conf.d/kde_settings.conf

systemctl --user daemon-reload
systemctl --user enable --now aeroshell-orb-fix.service
echo "System files installed."
