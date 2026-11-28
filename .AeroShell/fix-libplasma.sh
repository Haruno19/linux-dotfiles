#!/bin/bash
# VTP's patched libplasma can carry an older version number than Arch's package
# (e.g. 6.8.1 vs 6.8.2). Both end up in /usr/lib, and ldconfig (run after every
# pacman transaction, and by ldconfig.service at boot after updates) points the
# soname link at the HIGHER version, i.e. the stock lib. Plasma then loads
# without VTP's patches and VistaStart's menu breaks.
# Fix: copy the patched build over the stock file names too, so whichever file
# ldconfig picks is VTP's.

MANIFEST="$HOME/.AeroShell/vistathemeplasma/manifest/libplasma_install_manifest.txt"
[ -f "$MANIFEST" ] || { echo "No libplasma manifest at $MANIFEST"; exit 1; }

changed=
for lib in libPlasma libPlasmaQuick; do
    vtp=$(grep -E "/$lib\.so\.[0-9]+\.[0-9]+\.[0-9]+$" "$MANIFEST" | head -1)
    [ -f "$vtp" ] && [ ! -L "$vtp" ] || { echo "VTP $lib not found ($vtp)"; exit 1; }
    for stock in $(pacman -Qlq libplasma | grep -E "/$lib\.so\.[0-9]+\.[0-9]+\.[0-9]+$"); do
        [ "$stock" = "$vtp" ] && continue
        if ! cmp -s "$vtp" "$stock"; then
            echo "Replacing stock $stock with VTP build $(basename "$vtp")"
            # install unlinks the target first; overwriting in place (cp) crashes
            # every running process that has the old library mapped (KWin included)
            sudo install -m755 "$vtp" "$stock" || exit 1
            changed=1
        fi
    done
done
# Old VTP builds left behind by a previous version (e.g. .so.6.8.1 after the fork
# moved to 6.8.2): not in the current manifest and not owned by pacman
for f in /usr/lib/libPlasma.so.[0-9]*.[0-9]*.[0-9]* /usr/lib/libPlasmaQuick.so.[0-9]*.[0-9]*.[0-9]*; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    grep -qxF "$f" "$MANIFEST" && continue
    pacman -Qqo "$f" &>/dev/null && continue
    echo "Removing stale old VTP build $f"
    sudo rm -f -- "$f"   # unlinking is safe even if something still has it loaded
    changed=1
done
[ -n "$changed" ] && sudo ldconfig

# Verify the soname links now resolve to VTP's code
ok=1
for lib in libPlasma libPlasmaQuick; do
    vtp=$(grep -E "/$lib\.so\.[0-9]+\.[0-9]+\.[0-9]+$" "$MANIFEST" | head -1)
    link=$(ls /usr/lib/$lib.so.[0-9]* 2>/dev/null | grep -E "/$lib\.so\.[0-9]+$" | head -1)
    if cmp -s "$(readlink -f "$link")" "$vtp"; then
        echo "OK  $link -> $(readlink "$link") (VTP build)"
    else
        echo "BAD $link -> $(readlink "$link") is not the VTP build"; ok=
    fi
done
[ -n "$ok" ] && [ -n "$changed" ] && echo "Fixed. Log out and back in (or restart plasmashell)."
[ -n "$ok" ]
