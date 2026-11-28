#!/bin/bash
# Put VistaStart's floating orb back on the taskbar. On Wayland it sometimes gets
# dropped at the top-left corner (a known VTP issue), e.g. after unlocking the
# screen. Turning "floating orb" off and on again recreates that window in place.
# The KWin script ~/.local/share/kwin/scripts/aeroshell-orb-fullscreen does this
# automatically whenever the orb leaves the bottom of the screen; this is the
# manual version.

toggle() {
    local state=$1
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
        panels().forEach(function (p) {
            p.widgets('io.gitgud.catpswin56.vistastart').forEach(function (w) {
                w.currentConfigGroup = ['General'];
                if ($state === false && w.readConfig('stickOutOrb', true) !== true) return;
                w.writeConfig('stickOutOrb', $state);
            });
        });" >/dev/null
}

fix() {
    toggle false
    sleep 0.5
    toggle true
}

fix
