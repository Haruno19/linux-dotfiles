// VistaStart's floating orb is a tooltip-type window, which KWin stacks above
// everything, fullscreen games included. Make it invisible (it already ignores
// input) while the active window is fullscreen on the orb's screen.

const ORB_CAPTION = "__AEROSHELL_STARTBUTTON";

function isOrb(w) {
    return w && w.caption === ORB_CAPTION;
}

function update() {
    const active = workspace.activeWindow;
    const fullscreen = active && !isOrb(active) && active.fullScreen;
    workspace.windowList().forEach(function (w) {
        if (isOrb(w)) {
            w.opacity = (fullscreen && active.output === w.output) ? 0 : 1;
        }
    });
}

function watch(w) {
    if (isOrb(w)) {
        update();   // orb (re)created, e.g. by orb-fix.sh
        return;
    }
    w.fullScreenChanged.connect(update);
    w.outputChanged.connect(update);
}

workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);
workspace.windowActivated.connect(update);
update();
