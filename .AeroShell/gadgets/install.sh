#!/bin/bash
# Install (or update) the sidebar gadgets kept here into ~/.local/share/plasma/plasmoids.
# They're copied, not stowed: KPackage refuses files that are symlinks pointing
# outside the package. Run again after editing one, then restart plasmashell
# (systemctl --user restart plasma-plasmashell) to load the new version.
set -e
cd "$(dirname "$(readlink -f "$0")")"
for pkg in */metadata.json; do
    dir=${pkg%/metadata.json}
    # (each folder is named after its plugin id)
    if [ -d "$HOME/.local/share/plasma/plasmoids/$dir" ]; then
        kpackagetool6 -t Plasma/Applet -u "$dir"
    else
        kpackagetool6 -t Plasma/Applet -i "$dir"
    fi
done
