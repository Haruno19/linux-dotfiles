#!/bin/bash
# Open the Vista-style "Shut Down Windows" dialog (shutdown-dialog/ShutdownDialog.qml).
# VistaStart's power button runs this (patches/vistastart-shutdown-dialog.patch).
#   shutdown-dialog.sh             open it
#   shutdown-dialog.sh --dry-run   open it, but only print the chosen action
dir=$(dirname "$(readlink -f "$0")")

# Only one dialog at a time (a second click on the button does nothing)
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/aeroshell-shutdown-dialog.lock"
flock -n 9 || exit 0

# --apptype widget gives Qt Quick the full KDE/Kvantum style (Aero buttons, combo box)
export QT_QUICK_CONTROLS_STYLE=${QT_QUICK_CONTROLS_STYLE:-org.kde.desktop}
exec /usr/lib/qt6/bin/qml --apptype widget "$dir/shutdown-dialog/ShutdownDialog.qml" -- "$@"
