#!/bin/bash
# Link these dotfiles into ~ with GNU Stow, and optionally put the system files
# (outside ~) in place.
#   ./install.sh            fetch the pinned VTP source (first run), then stow into ~
#                           (dry run first; stops on conflicts)
#   ./install.sh --system   also install the system/ files with sudo (pacman hold,
#                           login screen settings)
set -e
cd "$(dirname "$(readlink -f "$0")")"

command -v stow >/dev/null || { echo "Install stow first: sudo pacman -S stow"; exit 1; }

# VistaThemePlasma source: the pinned submodules (vtp/, vtp-repos/). On a machine
# that already has a VTP clone, move that one in; otherwise fetch them once.
if [ -f .gitmodules ] && [ ! -e vtp/.git ]; then
    if [ -d "$HOME/.AeroShell/vistathemeplasma/.git" ] && [ ! -L "$HOME/.AeroShell/vistathemeplasma" ]; then
        bash .AeroShell/vtp-setup.sh adopt
    else
        bash .AeroShell/vtp-setup.sh init
    fi
fi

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
# SDDM: Vista login theme, cursor, font + the theme's own options (clock etc.)
sudo install -Dm644 system/etc/sddm.conf.d/kde_settings.conf /etc/sddm.conf.d/kde_settings.conf
sudo install -Dm644 system/usr/share/sddm/themes/vista-theme-mod/theme.conf.user \
    /usr/share/sddm/themes/vista-theme-mod/theme.conf.user
# Surface: hid-multitouch in the initramfs (Type Cover touchpad, see the conf file)
if ! cmp -s system/etc/mkinitcpio.conf.d/surface-typecover.conf /etc/mkinitcpio.conf.d/surface-typecover.conf; then
    sudo install -Dm644 system/etc/mkinitcpio.conf.d/surface-typecover.conf /etc/mkinitcpio.conf.d/surface-typecover.conf
    sudo mkinitcpio -P
fi
# Surface: the Wayland login screen uses this session's display setup (1.45 scale)
# and input settings. Re-run after changing scaling.
sudo install -d -o sddm -g sddm -m755 /var/lib/sddm/.config
sudo install -m644 -o sddm -g sddm "$HOME/.config/kwinoutputconfig.json" "$HOME/.config/kcminputrc" /var/lib/sddm/.config/
# Surface: reconnect the Type Cover a few seconds after each login (touchpad fix)
sudo install -Dm755 system/usr/local/lib/surface/typecover-reset /usr/local/lib/surface/typecover-reset
sudo install -Dm644 system/etc/systemd/system/surface-typecover-reset.service /etc/systemd/system/surface-typecover-reset.service
sudo install -Dm644 system/etc/polkit-1/rules.d/50-surface-typecover-reset.rules /etc/polkit-1/rules.d/50-surface-typecover-reset.rules
sudo systemctl daemon-reload
systemctl --user daemon-reload
systemctl --user enable surface-typecover-reset.service
echo "System files installed."
