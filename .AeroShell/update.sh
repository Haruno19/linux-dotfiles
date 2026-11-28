#!/bin/bash
# Full system update that keeps VistaThemePlasma working.
#   update.sh            yay -Syu, then ask before upgrading held Plasma/Qt + rebuilding VTP
#   update.sh --auto     same, without asking (the `yay` wrapper in ~/.zshrc runs this)
#   update.sh --rebuild  only rebuild VTP (e.g. to pick up upstream fixes)
#   AERO_JOBS=8 ...      build with 8 parallel jobs instead of all CPU threads
#
# Plasma and Qt stay held for every other update (/etc/pacman.d/aeroshell-hold.conf).
# They're only upgraded here, and only when VTP has a branch for the new Plasma
# version, so the theme is always rebuilt right after.

VTP="$HOME/.AeroShell/vistathemeplasma"
HOLD_CONF=/etc/pacman.d/aeroshell-hold.conf
MODE=${1:-ask}

[ "$EUID" -eq 0 ] && { echo "Don't run this with sudo."; exit 1; }
cd "$VTP" || exit 1

say() { printf '\n\e[1;34m:: AeroShell:\e[0m %s\n' "$*"; }

# Repos (main + cloned components) whose upstream branch has new commits
upstream_changes() {
    local d b
    for d in . repos/*/; do
        b=$(git -C "$d" branch --show-current 2>/dev/null) || continue
        [ -n "$b" ] || continue
        if [ "$(timeout 15 git -C "$d" ls-remote origin "refs/heads/$b" 2>/dev/null | cut -f1)" != \
             "$(git -C "$d" rev-parse HEAD)" ]; then
            basename "$(realpath "$d")"
        fi
    done
}

rebuild() {
    # Keep sudo alive during the long build so it doesn't re-ask every few minutes
    sudo -v || exit 1
    ( while sleep 50; do sudo -n -v || exit; done ) &
    local keepalive=$!
    trap 'kill $keepalive 2>/dev/null' EXIT

    # install.sh puts VTP's default login wallpaper back over the one set in
    # System Settings > Login Screen, so save a custom one and restore it after
    local sddm_bg=/usr/share/sddm/themes/vista-theme-mod/background saved_bg=""
    if [ -f "$sddm_bg" ] && ! cmp -s "$sddm_bg" "${sddm_bg%/*}/default-background"; then
        saved_bg=$(mktemp) && cp "$sddm_bg" "$saved_bg"
    fi

    git pull
    # install.sh runs `cmake --build` with Makefiles, which is single-job by default.
    # Override the job count with e.g. AERO_JOBS=8 ~/.AeroShell/update.sh --rebuild
    export CMAKE_BUILD_PARALLEL_LEVEL=${AERO_JOBS:-$(nproc)}
    say "Building with $CMAKE_BUILD_PARALLEL_LEVEL parallel jobs."
    # Our own patches (~/.AeroShell/patches, tracked in ~/dotfiles) go on for the
    # build only, so the next `git pull` still sees a clean tree
    local applied=() p
    for p in "$HOME/.AeroShell/patches/"*.patch; do
        [ -e "$p" ] || continue
        if git apply "$p"; then
            applied+=("$p")
        else
            say "Patch $(basename "$p") no longer applies to VTP; building without it."
        fi
    done
    bash install.sh 2>&1 | tee install.log
    local status=${PIPESTATUS[0]}
    for p in "${applied[@]}"; do git apply -R "$p"; done
    if [ "$status" -ne 0 ] || ! tail -1 install.log | grep -q '^Done\.$'; then
        say "Rebuild FAILED. See $VTP/install.log"
        say "Plasma may be running without VTP's patches until this is fixed."
        exit 1
    fi
    if [ -n "$saved_bg" ]; then
        sudo install -m644 "$saved_bg" "$sddm_bg" && say "Kept your login screen wallpaper."
        rm -f "$saved_bg"
    fi
    # Make sure ldconfig can't pick the stock libplasma over VTP's patched one
    "$HOME/.AeroShell/fix-libplasma.sh"
    say "Rebuild finished. Log out and back in."
}

if [ "$MODE" = "--rebuild" ]; then
    rebuild
    exit
fi

# 1. Regular update (held packages stay put; AUR included when yay is available)
if command -v yay >/dev/null; then
    yay -Syu || exit 1
else
    sudo pacman -Syu || exit 1
fi

held=$(pacman -Qu $(pacman -Qqg plasma qt6) 2>/dev/null)
if [ -z "$held" ]; then
    changes=$(upstream_changes)
    if [ -n "$changes" ]; then
        say "Plasma/Qt are up to date, but VistaThemePlasma has upstream fixes in: $(echo $changes)"
        say "Apply them with: ~/.AeroShell/update.sh --rebuild"
    fi
    exit 0
fi

installed=$(pacman -Q plasma-workspace | awk '{print $2}')
available=$(pacman -Si plasma-workspace | sed -n 's/^Version *: //p')
target="Plasma/$(echo "$available" | cut -d. -f1,2)"
current=$(git branch --show-current)

say "Held Plasma/Qt updates:"; echo "$held"

# 2. Is VTP ready for that Plasma version?
if [ "$target" != "$current" ]; then
    if ! git ls-remote --exit-code --heads origin "$target" >/dev/null; then
        say "Plasma $available is out, but VistaThemePlasma has no $target branch yet."
        say "Keeping Plasma/Qt held at $installed for now; everything else is updated."
        exit 0
    fi
    say "VTP has a $target branch; switching from $current."
fi

if [ "$MODE" != "--auto" ]; then
    read -rp "Upgrade Plasma/Qt and rebuild VistaThemePlasma now (takes a while)? [y/N] " a
    [[ "$a" == [yY] ]] || exit 0
else
    say "Upgrading them and rebuilding VistaThemePlasma (takes a while)."
fi

# 3. Upgrade with the hold lifted (temporary pacman.conf without the Include line)
tmpconf=$(mktemp)
grep -vF "Include = $HOLD_CONF" /etc/pacman.conf > "$tmpconf"
sudo pacman --config "$tmpconf" -Su
rc=$?
rm -f "$tmpconf"
[ $rc -eq 0 ] || exit 1

# 4. Rebuild
if [ "$target" != "$current" ]; then
    git fetch origin "$target" && git checkout "$target" || exit 1
    rm -rf repos/libplasma   # shallow clone, can't switch branches; install.sh re-clones it
fi
rebuild
