#!/bin/bash
# Put VistaStart's floating orb back on the taskbar. On Wayland it sometimes gets
# dropped at the top-left corner (a known VTP issue), e.g. after unlocking the
# screen. Turning "floating orb" off and on again recreates that window in place.
#   orb-fix.sh           fix it once
#   orb-fix.sh --watch   fix it after every screen unlock (used by the systemd unit)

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

if [ "$1" = "--watch" ]; then
    # org.freedesktop.ScreenSaver.ActiveChanged(false) = screen unlocked
    dbus-monitor --session "type='signal',interface='org.freedesktop.ScreenSaver',member='ActiveChanged'" |
    last=0
    while read -r line; do
        # KDE emits the signal on two object paths; only act once per unlock
        if [[ "$line" == *"boolean false"* ]] && (( SECONDS - last > 5 )); then
            last=$SECONDS
            sleep 1.5   # let the session settle after unlocking
            fix
        fi
    done
else
    fix
fi
