#!/bin/bash
# VistaThemePlasma source as git submodules of ~/dotfiles, pinned to the
# commits that are installed (and known to work with ~/.AeroShell/patches).
#
#   vtp-setup.sh adopt    turn an existing VTP clone (~/.AeroShell/vistathemeplasma
#                         with its repos/) into the submodules, keeping exactly
#                         what is checked out, then record it. Run once per machine.
#   vtp-setup.sh init     after a fresh `git clone` of the dotfiles: fetch the
#                         pinned commits from the mirror and set up the links (no
#                         build). Also fixes the remotes of submodules already there.
#   vtp-setup.sh record   commit the commits checked out now as the pinned
#                         version (update.sh runs this after a successful build)
#   vtp-setup.sh mirror   copy what was fetched from upstream, and the pinned
#                         commits, to the mirror (update.sh and record run this)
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
#
# Mirror: all of them live in one private repo (the `url` in .gitmodules), each
# under its own prefix, the submodule's folder name (vtp, libplasma, ...):
#   refs/heads/<name>/<branch>      upstream's branches
#   refs/tags/<name>/<tag>          upstream's tags
#   refs/tags/pins/<name>/<sha12>   every commit the dotfiles ever pinned
# A branch upstream rewrote is kept as <name>/<branch>-before-<date> first.
# In each submodule, `origin` is upstream (`upstream` in .gitmodules), which
# update.sh and VTP's install.sh fetch and pull from, and `mirror` is the
# mirror, which only sees that submodule's prefix. Don't run `git submodule
# sync`: it would point origin at the mirror (`init` puts it back).

set -e
DOT="$HOME/dotfiles"
LINK="$HOME/.AeroShell/vistathemeplasma"
cd "$DOT"

say() { printf '\e[1;34m:: vtp-setup:\e[0m %s\n' "$*"; }

submodules() { git config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}'; }
mod() { git config -f .gitmodules "submodule.$1.$2" || true; }
pin() { git -C "$1" rev-parse HEAD | cut -c1-12; }    # a pinned commit's tag name

# origin = upstream, mirror = this submodule's prefix of the mirror
remotes() {
    local p=$1 name up url
    name=$(basename "$p")
    up=$(mod "$p" upstream)
    url=$(mod "$p" url)
    if [ -n "$up" ]; then
        git -C "$p" remote get-url origin >/dev/null 2>&1 || git -C "$p" remote add origin "$up"
        git -C "$p" remote set-url origin "$up"
        # a shallow clone fetching every branch would download their whole history
        if [ "$(git -C "$p" rev-parse --is-shallow-repository)" = true ]; then
            git -C "$p" config --replace-all remote.origin.fetch "+refs/heads/$(mod "$p" branch):refs/remotes/origin/$(mod "$p" branch)"
        else
            git -C "$p" config --replace-all remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
        fi
    fi
    git -C "$p" remote get-url mirror >/dev/null 2>&1 || git -C "$p" remote add mirror "$url"
    git -C "$p" remote set-url mirror "$url"
    git -C "$p" config --replace-all remote.mirror.fetch "+refs/heads/$name/*:refs/remotes/mirror/*"
    git -C "$p" config remote.mirror.tagOpt --no-tags
    git config "submodule.$p.url" "$url"    # the superproject's copy
}

# Put every submodule on its tracked branch at the commit it has now
on_branches() {
    local p br
    for p in $(submodules); do
        br=$(mod "$p" branch)
        [ -n "$br" ] || continue
        if [ "$(git -C "$p" branch --show-current)" != "$br" ]; then
            git -C "$p" checkout -q -B "$br"
        fi
        git -C "$p" config "branch.$br.remote" origin
        git -C "$p" config "branch.$br.merge" "refs/heads/$br"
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

# What the mirror has: refname -> sha, read once by mirror()
declare -A MIRROR_REFS

# Copy one submodule's upstream branches and tags, and the commit checked out,
# to the mirror (only what the mirror doesn't have yet). Never drops history:
# a branch upstream rewrote keeps its old tip under another name before it's
# replaced.
mirror_one() {
    local p=$1 name ref br sha old specs=() shallow
    name=$(basename "$p")
    shallow=$(git -C "$p" rev-parse --is-shallow-repository)
    while read -r sha ref; do
        br=${ref#refs/remotes/origin/}
        [ "$br" = HEAD ] && continue
        old=${MIRROR_REFS[refs/heads/$name/$br]}
        [ "$old" = "$sha" ] && continue
        if [ -n "$old" ] && [ "$shallow" = false ]; then
            git -C "$p" cat-file -e "$old^{commit}" 2>/dev/null || git -C "$p" fetch -q mirror || true
            if ! git -C "$p" merge-base --is-ancestor "$old" "$sha" 2>/dev/null; then
                specs+=("$old:refs/heads/$name/$br-before-$(date +%Y%m%d)" "+$ref:refs/heads/$name/$br")
                continue
            fi
        fi
        specs+=("$ref:refs/heads/$name/$br")    # a shallow clone can't tell: never forces
    done < <(git -C "$p" for-each-ref --format='%(objectname) %(refname)' refs/remotes/origin/)
    while read -r sha ref; do
        case "$ref" in pins/*) continue ;; esac
        # tags don't move; one upstream moved anyway keeps its first version here
        [ -n "${MIRROR_REFS[refs/tags/$name/$ref]}" ] && continue
        specs+=("refs/tags/$ref:refs/tags/$name/$ref")
    done < <(git -C "$p" for-each-ref --format='%(objectname) %(refname:strip=2)' refs/tags/)
    ref="refs/tags/pins/$name/$(pin "$p")"
    [ -n "${MIRROR_REFS[$ref]}" ] || specs+=("HEAD:$ref")
    [ ${#specs[@]} -gt 0 ] || return 0
    # (GitHub's "create a pull request" notes are noise for a mirror)
    git -C "$p" push -q mirror "${specs[@]}" 2> >(grep -v '^remote:' >&2)
}

mirror() {
    local p sha ref fail=0 url
    url=$(mod vtp url)
    while read -r sha ref; do MIRROR_REFS[$ref]=$sha; done < <(git ls-remote "$url") \
        || { say "Can't reach the mirror ($url)."; return 1; }
    [ ${#MIRROR_REFS[@]} -gt 0 ] || { say "Can't reach the mirror ($url)."; return 1; }
    for p in $(submodules); do
        [ -e "$p/.git" ] || continue
        mirror_one "$p" || { say "$(basename "$p"): copying it to the mirror failed."; fail=1; }
    done
    [ $fail = 0 ] && say "Mirror up to date: $url"
    return $fail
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
    mirror || say "Run ~/.AeroShell/vtp-setup.sh mirror again before pushing the dotfiles."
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
        up=$(git -C "$p" remote get-url origin)
        br=$(git -C "$p" branch --show-current)
        if ! git config -f .gitmodules "submodule.$p.path" >/dev/null; then
            git submodule add -q "$up" "$p"    # a component the mirror doesn't have yet
            git config -f .gitmodules "submodule.$p.upstream" "$up"
            git config -f .gitmodules "submodule.$p.url" "$(mod vtp url)"
        fi
        if [ -n "$br" ]; then git config -f .gitmodules "submodule.$p.branch" "$br"; fi
    done
    # cloned shallow from the mirror (they're big); fetch only what's needed
    git config -f .gitmodules submodule.vtp.shallow true
    git config -f .gitmodules submodule.vtp-repos/libplasma.shallow true
    # the vtp/repos link, build output and logs aren't changes
    for p in vtp vtp-repos/*; do git config -f .gitmodules "submodule.$p.ignore" untracked; done
    git submodule init -q
    git submodule absorbgitdirs
    for p in $(submodules); do remotes "$p"; done
    links
    on_branches
    record
    ;;
init)
    git submodule init -q
    for p in $(submodules); do
        name=$(basename "$p")
        if [ ! -e "$p/.git" ]; then
            # Clone only this submodule's branch from the mirror (a plain
            # `git submodule update` would download all of the mirror's repos)
            url=$(mod "$p" url)
            br=$(mod "$p" branch)
            sha=$(git ls-tree HEAD "$p" | awk '{print $3}')
            depth=()
            [ "$(mod "$p" shallow)" = true ] && depth=(--depth 1)
            say "Fetching $name ${sha:0:12} from the mirror"
            rmdir "$p" 2>/dev/null || true
            git clone -q --no-checkout --single-branch --branch "$name/$br" "${depth[@]}" --origin mirror "$url" "$p"
            # the pinned commit may not be the branch tip; its pins/ tag always has it
            git -C "$p" cat-file -e "$sha^{commit}" 2>/dev/null \
                || git -C "$p" fetch -q "${depth[@]}" mirror "refs/tags/pins/$name/${sha:0:12}"
            git -C "$p" checkout -q -B "$br" "$sha"
            git -C "$p" branch -q -D "$name/$br"
            git -C "$p" update-ref -d "refs/remotes/mirror/$name/$br"
        fi
        remotes "$p"
    done
    git submodule absorbgitdirs
    links
    on_branches
    say "VTP source is ready at the pinned commits. Build it with: ~/.AeroShell/update.sh --rebuild"
    ;;
record)
    record
    ;;
mirror)
    mirror
    ;;
*)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
