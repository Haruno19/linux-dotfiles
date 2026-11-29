#!/bin/bash
# Fully remove VistaThemePlasma and put the stock Plasma packages back.
# Run it from your normal user (not sudo); it asks for sudo itself.

AERO="$HOME/.AeroShell"
VTP="$AERO/vistathemeplasma"
HOLD_CONF=/etc/pacman.d/aeroshell-hold.conf
BUILD_DEPS=(kvantum plasma-wayland-protocols qt6-wayland)   # installed only for VTP
# VTP build deps that pacman had as plain dependencies; marked explicit on 2026-11-28
# so `pacman -Qdt` doesn't list them as orphans. Step 5 marks them back as deps.
MARKED_EXPLICIT=(extra-cmake-modules curl qt6-virtualkeyboard qt6-multimedia qt6-5compat
                 plasma5support plasma-workspace wayland-protocols vulkan-headers)

ask() { read -rp "$1 [y/N] " a; [[ "$a" == [yY] ]]; }

[ "$EUID" -eq 0 ] && { echo "Don't run this with sudo."; exit 1; }
ask "Uninstall VistaThemePlasma?" || exit 1
sudo -v || exit 1

# 1. Your old look first, so Plasma isn't left pointing at removed themes
if [ -d "$AERO/snapshot" ] && ask "Restore your pre-Vista settings snapshot ($(cat "$AERO/snapshot/date"))?"; then
    "$AERO/rollback.sh" restore
fi

# 2. Delete every file the build installed (straight from the install manifests,
#    so this works even if the build folders are gone)
for m in "$VTP"/manifest/*_install_manifest.txt; do
    echo "Removing files from $(basename "$m" _install_manifest.txt)"
    while IFS= read -r f; do
        case "$f" in
            /usr/*|/etc/xdg/*|/etc/fonts/conf.d/*|/etc/systemd/user/*) ;;
            *) echo "  skipping unexpected path: $f"; continue ;;
        esac
        # libplasma's own files come back with the pacman reinstall below
        pacman -Qqo "$f" &>/dev/null && continue
        sudo rm -f -- "$f"
    done < "$m"
done
sudo rmdir --ignore-fail-on-non-empty /etc/xdg/vistathemeplasma /usr/share/vistathemeplasma \
    "/usr/share/icons/Windows Vista Aero" /usr/lib/qt6/qml/vistathemeplasma 2>/dev/null

# 3. Stock packages back
sudo pacman -S libplasma polkit-kde-agent

# 4. Remove the update hold
if [ -f "$HOLD_CONF" ]; then
    sudo sed -i "\#^Include = $HOLD_CONF#d" /etc/pacman.conf
    sudo rm -f "$HOLD_CONF"
    echo "Removed the Plasma/Qt update hold from pacman.conf"
fi

# 5. Build deps, only the ones nothing else needs
# Hand the explicit-marked ones back to pacman as deps; any that nothing needs
# will then show up in `pacman -Qdtq` like normal orphans.
installed=()
for p in "${MARKED_EXPLICIT[@]}"; do pacman -Qq "$p" &>/dev/null && installed+=("$p"); done
[ ${#installed[@]} -gt 0 ] && sudo pacman -D --asdeps "${installed[@]}" >/dev/null
unneeded=()
for p in "${BUILD_DEPS[@]}"; do
    pacman -Qi "$p" &>/dev/null || continue
    [ "$(pacman -Qi "$p" | sed -n 's/^Required By *: //p')" = "None" ] && unneeded+=("$p")
done
if [ ${#unneeded[@]} -gt 0 ] && ask "Remove build dependencies ${unneeded[*]}?"; then
    sudo pacman -Rs "${unneeded[@]}"
fi

# 6. Extras added on top of VTP: Segoe UI Variable fallback, orb KWin script, yay wrapper
rm -f "$HOME/.config/fontconfig/conf.d/60-aeroshell-segoe-ui.conf"
systemctl --user disable --now aeroshell-orb-fix.service 2>/dev/null   # older setups had a watcher unit
rm -f "$HOME/.config/systemd/user/aeroshell-orb-fix.service"
kwriteconfig6 --file kwinrc --group Plugins --key aeroshell-orb-fullscreenEnabled --delete
rm -rf "$HOME/.local/share/kwin/scripts/aeroshell-orb-fullscreen"
kwriteconfig6 --file kwinrc --group Plugins --key aeroshell-orb-elevateEnabled --delete
rm -rf "$HOME/.local/share/kwin/effects/aeroshell-orb-elevate"
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null
# drop the block from "# AeroShell: plain `yay`" through the wrapper's closing brace
sed -i --follow-symlinks '/^# AeroShell: plain `yay`/,/^}$/d' "$HOME/.zshrc"   # edits ~/dotfiles/.zshrc through the link
echo "Removed the yay wrapper from ~/.zshrc (open a new terminal for plain yay)"

# 7. Refresh caches
sudo update-mime-database /usr/share/mime
sudo update-mime-database /usr/local/share/mime 2>/dev/null
sudo fc-cache -f >/dev/null
systemctl --user daemon-reload
kbuildsycoca6 --noincremental &>/dev/null
rm -f "$HOME/.config/vistathemeplasmarc"

echo
echo "Done. Reboot (or at least log out and back in) to finish."
if [ -L "$VTP" ]; then
    echo "The VTP source stays in ~/dotfiles/vtp and ~/dotfiles/vtp-repos (git submodules of the dotfiles)."
else
    echo "The source is still in $AERO; delete it with: rm -rf $AERO"
fi
echo "Configs tracked in ~/dotfiles were only unlinked here; delete them from the repo (and commit)"
echo "if you are done with VistaThemePlasma, otherwise a later \`stow .\` brings them back."
