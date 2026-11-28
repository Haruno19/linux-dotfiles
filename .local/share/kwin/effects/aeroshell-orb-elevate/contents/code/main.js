// While switching desktops, the Slide effect "elevates" the panel so it is drawn
// above the windows sliding past, which also draws it over VistaStart's floating
// orb (the orb pokes up out of the panel). Elevate the orb too for as long as that
// animation runs, so it stays on top; drop it again once the animation is over.
"use strict";

const ORB_CAPTION = "__AEROSHELL_STARTBUTTON";
let raised = [];

function lower() {
    raised.forEach(function (w) { effects.setElevatedWindow(w, false); });
    raised = [];
}

function raise() {
    lower();
    effects.stackingOrder.forEach(function (w) {
        if (w.caption === ORB_CAPTION) {
            effects.setElevatedWindow(w, true);
            raised.push(w);
        }
    });
}

effects.desktopChanged.connect(raise);
effects.hasActiveFullScreenEffectChanged.connect(function () {
    if (!effects.hasActiveFullScreenEffect) lower();
});
effects.screenLockingChanged.connect(lower);
effects.windowDeleted.connect(function (w) {
    raised = raised.filter(function (r) { return r !== w; });
});
