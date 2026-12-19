#!/bin/bash
# Full system update that keeps VistaThemePlasma working, without ever updating
# VTP itself behind your back.
#
#   update.sh            yay -Syu; ask before upgrading held Plasma/Qt
#   update.sh --auto     same, but upgrade held Plasma/Qt without asking
#                        (the `yay` wrapper in ~/.zshrc runs this)
#   update.sh --vtp      only check VTP for new commits and offer to install them
#   update.sh --rebuild  rebuild the VTP version you have now (no new VTP code)
#   AERO_JOBS=8 ...      build with 8 parallel jobs instead of all CPU threads
#
# Plasma and Qt stay held for every other update (/etc/pacman.d/aeroshell-hold.conf).
# When they have updates, they're upgraded here and the *current* VTP version is
# rebuilt against them. New VTP commits are never pulled automatically: they're
# shown as a changelog in their own section, and only installed if you type
# "update". The one exception is a new Plasma major/minor version (e.g. 6.8 -> 6.9),
# which needs VTP's branch for that version; that also asks you first.
#
# The VTP source is a set of git submodules of ~/dotfiles (see vtp-setup.sh), so
# after every successful build the installed commits are recorded there: the
# dotfiles repo always pins the VTP version that is installed and works with
# ~/.AeroShell/patches.
# Every upstream fetch here, and every pinned commit, is also copied to the
# private mirror the submodules clone from, so a VTP repo being rewritten or
# deleted upstream can't take the pinned version with it.

VTP="$HOME/.AeroShell/vistathemeplasma"
# The patches in ~/dotfiles itself: ~/.AeroShell/patches only has stow's links,
# and a patch added since the last `stow` has none
PATCHES="$(dirname "$(readlink -f "$0")")/patches"
HOLD_CONF=/etc/pacman.d/aeroshell-hold.conf
MODE=${1:-ask}

[ "$EUID" -eq 0 ] && { echo "Don't run this with sudo."; exit 1; }
cd "$VTP" || exit 1

say() { printf '\n\e[1;34m:: AeroShell:\e[0m %s\n' "$*"; }

REPOS=(. repos/*/)

# --- VTP changelog ------------------------------------------------------------

# Fetch every VTP repo (no merge, the working tree is untouched) and print the
# new upstream commits per repo. Prints nothing when VTP is up to date.
vtp_changelog() {
    local d name n
    for d in "${REPOS[@]}"; do
        git -C "$d" config "branch.$(git -C "$d" branch --show-current).remote" >/dev/null || continue
        timeout 60 git -C "$d" fetch --quiet 2>/dev/null || continue
        git -C "$d" rev-parse --verify --quiet '@{u}' >/dev/null || continue
        n=$(git -C "$d" rev-list --count --no-merges 'HEAD..@{u}' 2>/dev/null)
        [ "${n:-0}" -gt 0 ] || continue
        name=$(basename "$(realpath "$d")")
        printf '\n  \e[1m%s\e[0m  (%d new commit%s)\n' "$name" "$n" "$([ "$n" -gt 1 ] && echo s)"
        git -C "$d" log --no-merges --format='    %ad  %s' --date=short -n 15 'HEAD..@{u}'
        [ "$n" -gt 15 ] && printf '    ... and %d more\n' $((n - 15))
    done
}

# Copy what vtp_changelog just fetched from upstream to the private mirror
# (see vtp-setup.sh), so the mirror keeps up even when VTP isn't updated.
mirror_sync() {
    [ -L "$VTP" ] && [ -x "$HOME/.AeroShell/vtp-setup.sh" ] || return 0
    "$HOME/.AeroShell/vtp-setup.sh" mirror >/dev/null 2>&1 \
        || say "Couldn't update the VTP mirror (offline?); the next update tries again."
}

# Show the changelog in a box that can't be mistaken for a pacman prompt, and
# return 0 only if the user types "update". Enter (or anything else) = keep.
offer_vtp_update() {
    local log=$1 why=$2 answer
    printf '\n\e[1;33m'
    printf '  ##################################################################\n'
    printf '  #                                                                #\n'
    printf '  #   VISTATHEMEPLASMA UPDATE AVAILABLE                            #\n'
    printf '  #                                                                #\n'
    printf '  ##################################################################\e[0m\n'
    [ -n "$why" ] && printf '\n  %s\n' "$why"
    printf '%s\n' "$log"
    printf '\n  Your current VTP keeps working as it is. Installing these changes pulls\n'
    printf '  the new code and rebuilds the theme (takes a while).\n\n'
    if [ ! -t 0 ]; then
        say "No terminal to ask on; keeping your current VTP."
        return 1
    fi
    read -rp $'  \e[1;33mType "update" to install them, or press Enter to keep your current VTP: \e[0m' answer
    [ "$answer" = "update" ] && return 0
    say "Keeping your current VTP. Run ~/.AeroShell/update.sh --vtp to see this again."
    return 1
}

# --- build --------------------------------------------------------------------

# rebuild pinned|pull
#   pinned: build exactly the VTP commits checked out now.
#   pull:   pull new VTP code first (only after you typed "update"), in the main
#           repo and every component, then build that.
# VTP's install.sh runs `git pull` and `git checkout <branch>` in each component,
# so it always runs with a `git` wrapper that skips both: the pulls happen here,
# before our patches go on (a pull in a patched component could fail).
rebuild() {
    local how=${1:-pinned}

    # Keep sudo alive during the long build so it doesn't re-ask every few minutes
    sudo -v || exit 1
    ( while sleep 50; do sudo -n -v || exit; done ) &
    local keepalive=$!
    local shim
    shim=$(mktemp -d)
    trap 'kill $keepalive 2>/dev/null; rm -rf "$shim"' EXIT

    # install.sh puts VTP's default login wallpaper back over the one set in
    # System Settings > Login Screen, so save a custom one and restore it after
    local sddm_bg=/usr/share/sddm/themes/vista-theme-mod/background saved_bg=""
    if [ -f "$sddm_bg" ] && ! cmp -s "$sddm_bg" "${sddm_bg%/*}/default-background"; then
        saved_bg=$(mktemp) && cp "$sddm_bg" "$saved_bg"
    fi

    if [ "$how" = pull ]; then
        say "Pulling the new VistaThemePlasma code."
        git pull || exit 1
        local d
        for d in repos/*/; do
            git -C "$d" pull -q --ff-only || say "Couldn't pull $(basename "$d"); building the version it has."
        done
    else
        say "Rebuilding your current VistaThemePlasma version (no new VTP code)."
    fi
    printf '#!/bin/bash\ncase "$1" in pull|checkout) echo "(AeroShell: kept at its current version)"; exit 0 ;; esac\nexec /usr/bin/git "$@"\n' > "$shim/git"
    chmod +x "$shim/git"

    # install.sh runs `cmake --build` with Makefiles, which is single-job by default.
    # Override the job count with e.g. AERO_JOBS=8 ~/.AeroShell/update.sh --rebuild
    export CMAKE_BUILD_PARALLEL_LEVEL=${AERO_JOBS:-$(nproc)}
    say "Building with $CMAKE_BUILD_PARALLEL_LEVEL parallel jobs."
    # Our own patches (~/.AeroShell/patches, tracked in ~/dotfiles) go on for the
    # build only, so the next `git pull` still sees a clean tree. patches/*.patch
    # are for the main repo, patches/<component>/*.patch for repos/<component>.
    local applied=() p dir
    for p in "$PATCHES/"*.patch "$PATCHES/"*/*.patch; do
        [ -e "$p" ] || continue
        dir=.
        [ "$(dirname "$p")" = "$PATCHES" ] || dir="repos/$(basename "$(dirname "$p")")"
        if [ -d "$dir" ] && git -C "$dir" apply "$p"; then
            applied+=("$dir" "$p")
        else
            say "Patch ${p#"$PATCHES/"} no longer applies to VTP; building without it."
        fi
    done
    PATH="$shim:$PATH" bash install.sh 2>&1 | tee install.log
    local status=${PIPESTATUS[0]} i
    for ((i = 0; i < ${#applied[@]}; i += 2)); do git -C "${applied[i]}" apply -R "${applied[i+1]}"; done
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
    # This version builds and works with the patches: pin it in ~/dotfiles
    if [ -L "$VTP" ] && [ -x "$HOME/.AeroShell/vtp-setup.sh" ]; then
        "$HOME/.AeroShell/vtp-setup.sh" record
    fi
    say "Rebuild finished. Log out and back in."
}

# Move every VTP repo that follows the current Plasma branch to the branch for
# the new Plasma version (only repos that have that branch upstream), so the
# build that follows uses it. Also updates the branch in ~/dotfiles/.gitmodules.
switch_branch() {
    local from=$1 to=$2 d depth mod
    for d in "${REPOS[@]}"; do
        [ "$(git -C "$d" branch --show-current)" = "$from" ] || continue
        git -C "$d" ls-remote --exit-code --heads origin "$to" >/dev/null || continue
        depth=(); [ "$(git -C "$d" rev-parse --is-shallow-repository)" = true ] && depth=(--depth 1)
        git -C "$d" fetch -q "${depth[@]}" origin "+refs/heads/$to:refs/remotes/origin/$to" || return 1
        git -C "$d" checkout -q -B "$to" "origin/$to" || return 1
        git -C "$d" config --get-all remote.origin.fetch | grep -qE "refs/heads/(\*|$to):" \
            || git -C "$d" config --add remote.origin.fetch "+refs/heads/$to:refs/remotes/origin/$to"
        git -C "$d" config "branch.$to.remote" origin
        git -C "$d" config "branch.$to.merge" "refs/heads/$to"
        mod="$(realpath --relative-to="$HOME/dotfiles" "$(realpath "$d")")"
        if [ -f "$HOME/dotfiles/.gitmodules" ] && git -C "$HOME/dotfiles" config -f .gitmodules "submodule.$mod.path" >/dev/null; then
            git -C "$HOME/dotfiles" config -f .gitmodules "submodule.$mod.branch" "$to"
        fi
        say "$(basename "$(realpath "$d")") is now on $to."
    done
}

# --- modes --------------------------------------------------------------------

if [ "$MODE" = "--rebuild" ]; then
    rebuild pinned
    exit
fi

if [ "$MODE" = "--vtp" ]; then
    say "Checking VistaThemePlasma for new commits..."
    log=$(vtp_changelog)
    mirror_sync
    if [ -z "$log" ]; then
        say "VistaThemePlasma is up to date."
        exit 0
    fi
    offer_vtp_update "$log" && rebuild pull
    exit
fi

# 1. Regular update (held packages stay put; AUR included when yay is available)
if command -v yay >/dev/null; then
    yay -Syu || exit 1
else
    sudo pacman -Syu || exit 1
fi

# 2. New VTP commits? Shown here, after pacman/yay is done, in their own box.
say "Checking VistaThemePlasma for new commits..."
vtp_log=$(vtp_changelog)
mirror_sync

held=$(pacman -Qu $(pacman -Qqg plasma qt6) 2>/dev/null)
installed=$(pacman -Q plasma-workspace | awk '{print $2}')
available=$(pacman -Si plasma-workspace | sed -n 's/^Version *: //p')
target="Plasma/$(echo "$available" | cut -d. -f1,2)"
current=$(git branch --show-current)

if [ -z "$held" ]; then
    # Nothing held: the only possible build is a VTP update the user asks for
    if [ -n "$vtp_log" ]; then
        offer_vtp_update "$vtp_log" && rebuild pull
    else
        say "Plasma/Qt and VistaThemePlasma are up to date."
    fi
    exit 0
fi

say "Held Plasma/Qt updates:"; echo "$held"

# 3. Decide how VTP gets built for the new Plasma/Qt
how=pinned
if [ "$target" != "$current" ]; then
    # New Plasma minor version: the current VTP branch is for the old one, so
    # upgrading Plasma means switching VTP to its branch for the new version.
    if ! git ls-remote --exit-code --heads origin "$target" >/dev/null; then
        say "Plasma $available is out, but VistaThemePlasma has no $target branch yet."
        say "Keeping Plasma/Qt held at $installed for now; everything else is updated."
        [ -n "$vtp_log" ] && offer_vtp_update "$vtp_log" && rebuild pull
        exit 0
    fi
    offer_vtp_update "$vtp_log" \
        "Plasma $available needs VTP's $target branch (you're on $current), so upgrading
  Plasma also means updating VTP. Say no to keep Plasma/Qt held at $installed." || exit 0
    how=switch
elif [ -n "$vtp_log" ]; then
    # Same Plasma version line: VTP is rebuilt either way; new VTP code only if asked
    offer_vtp_update "$vtp_log" \
        "Plasma/Qt are being upgraded and your VTP will be rebuilt for them either way." \
        && how=pull
fi

if [ "$MODE" != "--auto" ] && [ "$how" = pinned ]; then
    read -rp "Upgrade Plasma/Qt and rebuild your current VistaThemePlasma (takes a while)? [y/N] " a
    [[ "$a" == [yY] ]] || exit 0
else
    say "Upgrading Plasma/Qt, then rebuilding VistaThemePlasma (takes a while)."
fi

# 4. Upgrade with the hold lifted (temporary pacman.conf without the Include line)
tmpconf=$(mktemp)
grep -vF "Include = $HOLD_CONF" /etc/pacman.conf > "$tmpconf"
# VTP's patched libplasma can be versioned ahead of Arch's (its libPlasma.so.6.8.4
# while Arch still had 6.8.3). Those files belong to no package, so when Arch's
# libplasma catches up and ships the same paths, pacman refuses with "exists in
# filesystem". Let it overwrite them: the rebuild below installs VTP's again.
# (Paths as arguments: `pacman -Qo -` stops reading stdin early.)
overwrite=()
lp_manifest="$VTP/manifest/libplasma_install_manifest.txt"
if [ -f "$lp_manifest" ]; then
    while IFS= read -r f; do
        overwrite+=(--overwrite "$f")
    done < <(xargs -a "$lp_manifest" -d '\n' sh -c 'LC_ALL=C pacman -Qo -- "$@" 2>&1 >/dev/null' _ \
             | sed -n 's/^error: No package owns //p')
fi
sudo pacman --config "$tmpconf" -Su "${overwrite[@]}"
rc=$?
rm -f "$tmpconf"
[ $rc -eq 0 ] || exit 1

# 4b. AUR KWin plugins are built against the exact KWin version, so a new KWin
# (it's in the plasma group, so only ever upgraded here) needs them rebuilt
# from a clean build dir. They load again at the next login, like VTP.
for p in inputactions-kwin; do
    pacman -Q "$p" >/dev/null 2>&1 || continue
    say "Rebuilding $p for the new KWin."
    yay -S --rebuild --answerclean All --answerdiff None "$p" \
        || say "Couldn't rebuild $p; run: yay -S --rebuild --answerclean All $p"
done

# 5. Rebuild
if [ "$how" = switch ]; then
    # Everything is checked out at the new branch's tip; build exactly that
    switch_branch "$current" "$target" || exit 1
    rebuild pinned
else
    rebuild "$how"
fi
