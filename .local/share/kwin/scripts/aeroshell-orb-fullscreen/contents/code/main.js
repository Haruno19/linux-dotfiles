// Two fixes for VistaStart's floating start orb (a tooltip-type window titled
// __AEROSHELL_STARTBUTTON) on Wayland:
//
// 1. Hide it over fullscreen windows. Tooltips stack above everything,
//    fullscreen games included, so make it invisible (it already ignores input)
//    while the active window is fullscreen on the orb's screen.
//
// 2. Put it back when it gets dropped at the top-left corner (VTP Wayland issue
//    #5). That happens after a screen unlock, or when the monitor sleeps and
//    reconnects, and it can also end up too low after a plasmashell restart.
//    A correctly placed orb sits flush with the bottom of its screen; when it
//    isn't, toggle VistaStart's "stickOutOrb" off and on through
//    plasmashell, which recreates the orb in place (same as ~/.AeroShell/orb-fix.sh).

const ORB_CAPTION = "__AEROSHELL_STARTBUTTON";

function isOrb(w) {
    return w && w.caption === ORB_CAPTION;
}

function orbs() {
    return workspace.windowList().filter(isOrb);
}

// --- 1. fullscreen ----------------------------------------------------------

function updateOpacity() {
    const active = workspace.activeWindow;
    const fullscreen = active && !isOrb(active) && active.fullScreen;
    orbs().forEach(function (w) {
        w.opacity = (fullscreen && active.output === w.output) ? 0 : 1;
    });
}

// --- 2. misplaced orb -------------------------------------------------------

function misplaced(w) {
    if (!w.output) return false;               // no screen (monitor asleep): wait
    const screen = w.output.geometry;
    // too high (dropped at the top-left) or too low (seen after a plasmashell restart)
    return Math.abs(screen.bottom - w.frameGeometry.bottom) > 8;
}

function stickOutOrb(state) {
    callDBus("org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript",
        "panels().forEach(function (p) {" +
        "  p.widgets('io.gitgud.catpswin56.vistastart').forEach(function (w) {" +
        "    w.currentConfigGroup = ['General'];" +
        "    w.writeConfig('stickOutOrb', " + state + ");" +
        "  });" +
        "});");
}

let lastFix = 0;
let attempts = 0;

const restore = new QTimer();
restore.singleShot = true;
restore.interval = 500;
restore.timeout.connect(function () { log("orb: stickOutOrb on"); stickOutOrb(true); watchStart(); });

function log(msg) { print("aeroshell-orb: " + msg); }

// The "on" call can get lost while plasmashell is still starting (or restarts),
// which leaves stickOutOrb off: no floating orb, the orb is drawn inside the
// panel and cut to its height. For two minutes after the panel appears or a
// recreate, check every 5 s and turn it back on whenever no orb exists.
let watchUntil = 0;
const watchdog = new QTimer();
watchdog.singleShot = false;
watchdog.interval = 5000;
watchdog.timeout.connect(function () {
    if (Date.now() > watchUntil) { watchdog.stop(); return; }
    if (orbs().length > 0 || restore.active || afterPanel.active) return;
    log("orb: none found, turning stickOutOrb back on");
    stickOutOrb(true);
});
function watchStart() {
    watchUntil = Date.now() + 120000;
    if (!watchdog.active) watchdog.start();
}

// Wait for things to settle (a new orb is created at 0,0 and moved a moment
// later), then fix only if an orb is still out of place.
const settle = new QTimer();
settle.singleShot = true;
settle.interval = 2000;
settle.timeout.connect(function () {
    if (!orbs().some(misplaced)) { attempts = 0; return; }
    const now = Date.now();
    if (now - lastFix > 60000) attempts = 0;
    if (attempts >= 3) return;                  // don't loop if plasmashell keeps failing
    attempts++;
    lastFix = now;
    log("orb: misplaced, recreating it");
    stickOutOrb(false);
    restore.start();
});

function checkPlacement() {
    if (orbs().some(misplaced)) settle.start();
}

// --- 3. orb drawn before the panel (Surface) --------------------------------
// At login, and after a plasmashell restart, the orb window is created before
// the panel's. On the Surface (1.45 scaling) its window then has the right
// geometry but the orb is drawn too low inside it, so misplaced() can't see
// it. Recreate it once after the panel has appeared and settled.
const afterPanel = new QTimer();
afterPanel.singleShot = true;
afterPanel.interval = 3000;
afterPanel.timeout.connect(function () {
    if (orbs().length === 0) { watchStart(); return; }
    log("orb: recreating it after the panel appeared");
    stickOutOrb(false);
    restore.start();
});

function isPanel(w) {
    return w.dock && /plasmashell/.test(w.resourceClass);
}

// --- wiring -----------------------------------------------------------------

function watch(w) {
    if (isPanel(w)) afterPanel.start();
    if (isOrb(w)) {
        w.frameGeometryChanged.connect(checkPlacement);
        w.outputChanged.connect(checkPlacement);
        updateOpacity();
        checkPlacement();
        return;
    }
    w.fullScreenChanged.connect(updateOpacity);
    w.outputChanged.connect(updateOpacity);
}

workspace.windowList().forEach(watch);
workspace.windowAdded.connect(watch);
workspace.windowActivated.connect(updateOpacity);
workspace.screensChanged.connect(checkPlacement);
updateOpacity();
checkPlacement();
