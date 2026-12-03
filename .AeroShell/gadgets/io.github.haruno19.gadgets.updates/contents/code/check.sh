#!/bin/bash
# Pending updates for the Updates gadget, one per line: "<kind> <name> <old> <new>"
#   R  official repos (checkupdates: its own copy of the sync db, no root needed)
#   H  official, but held by ~/.AeroShell/update.sh (the plasma and qt6 groups)
#   A  AUR (yay -Qua)
#   E  <message>  a check failed (no network...)
held=$(pacman -Qqg plasma qt6 2>/dev/null)
out=$(checkupdates 2>/dev/null); rc=$?
case $rc in
    0) while read -r n old _ new _; do
           [ -n "$n" ] || continue
           if grep -qxF "$n" <<<"$held"; then k=H; else k=R; fi
           echo "$k $n $old $new"
       done <<<"$out" ;;
    2) ;;   # nothing to update
    *) echo "E checkupdates failed" ;;
esac
if command -v yay >/dev/null; then
    aur=$(yay -Qua 2>/dev/null) || true
    while read -r n old _ new _; do
        [ -n "$n" ] && echo "A $n $old $new"
    done <<<"$aur"
fi
exit 0
