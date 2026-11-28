// While switching desktops, the Slide effect "elevates" the panel so it is drawn
// above the windows sliding past, which also draws it over VistaStart's floating
// orb (the orb pokes up out of the panel). Elevate the orb too for as long as that
// animation runs, so it stays on top; drop it again once the animation is over.
//
// KWin draws elevated windows in the order they were elevated, so the orb has to
// be elevated *after* Slide elevates the panel:
// - Slide may handle a desktop change before or after this effect does (it depends
//   on load order), so raise the orb again once Slide has taken over the screen.
// - A touchpad/touchscreen swipe makes Slide follow the fingers (desktopChanging)
//   long before the switch completes (desktopChanged) when the fingers lift.
"use strict";

const ORB_CAPTION = "__AEROSHELL_STARTBUTTON";
let raised = [];
let switching = false;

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

function startSwitch() {
    switching = true;
    raise();
}

effects.desktopChanged.connect(startSwitch);
effects.desktopChanging.connect(function () {
    if (!switching) startSwitch();      // fires on every frame of a swipe
});
effects.hasActiveFullScreenEffectChanged.connect(function () {
    if (effects.hasActiveFullScreenEffect) {
        if (switching) raise();          // Slide just started and elevated the panel
    } else {
        switching = false;
        lower();
    }
});
effects.screenLockingChanged.connect(function () {
    switching = false;
    lower();
});
effects.windowDeleted.connect(function (w) {
    raised = raised.filter(function (r) { return r !== w; });
});
