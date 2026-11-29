#!/bin/bash
# VistaThemePlasma source as git submodules of ~/dotfiles, pinned to the
# commits that are installed (and known to work with ~/.AeroShell/patches).
#
#   vtp-setup.sh adopt    turn an existing VTP clone (~/.AeroShell/vistathemeplasma
#                         with its repos/) into the submodules, keeping exactly
#                         what is checked out, then record it. Run once per machine.
#   vtp-setup.sh init     after a fresh `git clone` of the dotfiles: fetch the
#                         pinned commits and set up the links (no build)
#   vtp-setup.sh record   commit the commits checked out now as the pinned
#                         version (update.sh runs this after a successful build)
#
# Layout (the main repo clones its components into repos/, which is gitignored
# there, so the components can't be submodules inside it; they sit next to it):
#   ~/dotfiles/vtp                 main VTP repo (submodule)
#   ~/dotfiles/vtp-repos/<name>    component repos (submodules)
#   ~/dotfiles/vtp/repos           -> ../vtp-repos
#   ~/.AeroShell/vistathemeplasma  -> ../dotfiles/vtp   (the path the scripts use)
#
# Each submodule is kept on its branch (not a detached HEAD), with its upstream
# set, so update.sh can show the VTP changelog and pull when asked.

set -e
DOT="$HOME/dotfiles"
LINK="$HOME/.AeroShell/vistathemeplasma"
cd "$DOT"

say() { printf '\e[1;34m:: vtp-setup:\e[0m %s\n' "$*"; }

submodules() { git config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}'; }

# Put every submodule on its tracked branch at the commit it has now
on_branches() {
    local p br
    for p in $(submodules); do
        br=$(git config -f .gitmodules "submodule.$p.branch" || true)
        [ -n "$br" ] || continue
        if [ "$(git -C "$p" branch --show-current)" != "$br" ]; then
            git -C "$p" checkout -q -B "$br"
        fi
        git -C "$p" config "branch.$br.remote" origin
        git -C "$p" config "branch.$br.merge" "refs/heads/$br"
        # a shallow clone may only fetch the pinned commit: make sure the branch is fetched
        git -C "$p" config --get-all remote.origin.fetch | grep -qE "refs/heads/(\*|$br):" \
            || git -C "$p" config --add remote.origin.fetch "+refs/heads/$br:refs/remotes/origin/$br"
    done
}

links() {
    [ -L vtp/repos ] || { rmdir vtp/repos 2>/dev/null || true; ln -s ../vtp-repos vtp/repos; }
    if [ ! -e "$LINK" ]; then
        mkdir -p "$(dirname "$LINK")"
        ln -s ../dotfiles/vtp "$LINK"
    fi
    [ "$(readlink -f "$LINK")" = "$DOT/vtp" ] || { say "$LINK isn't a link to $DOT/vtp; fix that by hand."; exit 1; }
}

record() {
    git add .gitmodules $(submodules)
    if git diff --cached --quiet -- .gitmodules $(submodules); then
        say "The pinned VTP version is already the one checked out."
        return
    fi
    local msg="VTP: pin the installed version"$'\n' p
    for p in $(submodules); do
        msg+=$'\n'"$(basename "$p") $(git -C "$p" rev-parse --short HEAD) ($(git -C "$p" log -1 --format=%cs))"
    done
    git commit -q -m "$msg" -- .gitmodules $(submodules)
    say "Recorded the installed VTP version: $(git log -1 --format='%h')"
    say "Push with: git -C ~/dotfiles push"
}

case "$1" in
adopt)
    src="$LINK"
    if [ -L "$src" ]; then say "Already adopted ($src is a link)."; exit 0; fi
    [ -d "$src/.git" ] || { say "No VTP clone at $src."; exit 1; }
    # stale CMake caches remember the old path and would stop the next build
    say "Removing the old build folders (the next rebuild builds from scratch)."
    find "$src" -name CMakeCache.txt -printf '%h\n' | while read -r b; do rm -rf "$b"; done

    # after `git pull` of a branch that already has the submodules, their
    # (uninitialized) folders exist and are empty
    for d in vtp vtp-repos/*; do [ -d "$d" ] && rmdir "$d" 2>/dev/null || true; done
    [ ! -e vtp ] || { say "$DOT/vtp exists and isn't empty."; exit 1; }

    say "Moving $src to $DOT/vtp"
    mv "$src" vtp
    mkdir -p vtp-repos
    for r in vtp/repos/*/; do mv "$r" vtp-repos/; done
    rmdir vtp/repos

    for p in vtp vtp-repos/*; do
        url=$(git -C "$p" remote get-url origin)
        br=$(git -C "$p" branch --show-current)
        if git config -f .gitmodules "submodule.$p.path" >/dev/null; then
            git config -f .gitmodules "submodule.$p.url" "$url"
        else
            git submodule add -q "$url" "$p"    # existing repo: just registered
        fi
        if [ -n "$br" ]; then git config -f .gitmodules "submodule.$p.branch" "$br"; fi
    done
    # cloned shallow upstream (they're big); fetch only what's needed
    git config -f .gitmodules submodule.vtp.shallow true
    git config -f .gitmodules submodule.vtp-repos/libplasma.shallow true
    # the vtp/repos link, build output and logs aren't changes
    for p in vtp vtp-repos/*; do git config -f .gitmodules "submodule.$p.ignore" untracked; done
    git submodule init -q
    git submodule absorbgitdirs
    links
    on_branches
    record
    ;;
init)
    git submodule sync -q
    for p in $(submodules); do
        if [ "$(git config -f .gitmodules "submodule.$p.shallow")" = true ]; then
            # the pinned commit may no longer be a branch tip upstream: fall back
            # to a full fetch if fetching it directly at depth 1 doesn't work
            git submodule update --init --depth 1 -- "$p" || git submodule update --init -- "$p"
        else
            git submodule update --init -- "$p"
        fi
    done
    links
    on_branches
    say "VTP source is ready at the pinned commits. Build it with: ~/.AeroShell/update.sh --rebuild"
    ;;
record)
    record
    ;;
*)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
