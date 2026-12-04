// Vista's "Shut Down Windows" dialog (the one Alt+F4 on the desktop opens),
// for VistaStart's power button. Run through ../shutdown-dialog.sh, which the
// start menu calls (see patches/vistastart-shutdown-dialog.patch).
//
// Uses Plasma's own session management (the same QML module VTP's
// Ctrl+Alt+Del screen uses), so every action goes through ksmserver/logind
// exactly like the start menu's built-in entries. Pass `-- --dry-run` to only
// print the chosen action.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Templates as T
import QtQuick.Window
import Qt.labs.platform as Platform

import org.kde.kirigami as Kirigami
import org.kde.plasma.private.sessions

QQC2.ApplicationWindow {
    id: win

    readonly property bool dryRun: Qt.application.arguments.indexOf("--dry-run") !== -1

    title: "Shut Down Windows"
    flags: Qt.Dialog
    visible: true

    width: 456
    // fixed size, fitted to the contents (never 0: Wayland refuses a 0-height
    // first frame, before the layout has run)
    readonly property int fitHeight: Math.max(200, content.implicitHeight)
    height: fitHeight
    minimumWidth: 456; maximumWidth: 456
    minimumHeight: fitHeight; maximumHeight: fitHeight

    SessionManagement { id: session }

    palette.windowText: "black"

    // Every choice the dialog can offer; ones this machine can't do are hidden
    readonly property var allActions: [
        { key: "switch",    text: "Switch user", ok: session.canSwitchUser,
          desc: "Keeps your programs running and lets someone else log on to this computer." },
        { key: "logout",    text: "Log off",     ok: session.canLogout,
          desc: "Closes all your programs and ends your session." },
        { key: "lock",      text: "Lock",        ok: session.canLock,
          desc: "Locks the computer. Your programs keep running, and your password is needed to get back in." },
        { key: "reboot",    text: "Restart",     ok: session.canReboot,
          desc: "Closes all open programs, shuts down Linux, and then starts it again." },
        { key: "sleep",     text: "Sleep",       ok: session.canSuspend,
          desc: "Keeps your session in memory and puts the computer in a low-power state, so you can quickly resume working." },
        { key: "hibernate", text: "Hibernate",   ok: session.canHibernate,
          desc: "Saves your session to disk and turns off the computer. Your programs are restored the next time you turn it on." },
        { key: "shutdown",  text: "Shut down",   ok: session.canShutdown,
          desc: "Closes all open programs, shuts down Linux, and then turns off your computer." }
    ]
    readonly property var actions: allActions.filter(a => a.ok)

    function run(key) {
        win.visible = false;
        if (dryRun) {
            console.log("shutdown-dialog: would run", key);
        } else {
            switch (key) {
            case "switch":    session.switchUser(); break;
            case "logout":    session.requestLogout(SessionManagement.Skip); break;
            case "lock":      session.lock(); break;
            case "reboot":    session.requestReboot(SessionManagement.Skip); break;
            case "sleep":     session.suspend(); break;
            case "hibernate": session.hibernate(); break;
            case "shutdown":  session.requestShutdown(SessionManagement.Skip); break;
            }
        }
        // The calls go out over D-Bus asynchronously: give them a moment
        // before the process exits
        quitTimer.start();
    }

    Timer { id: quitTimer; interval: 1500; onTriggered: Qt.quit() }

    Shortcut { sequence: "Escape"; onActivated: Qt.quit() }

    // Vista's dialog body is plain white, whatever the color scheme says
    Rectangle {
        anchors.fill: parent
        color: "white"

        ColumnLayout {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            // --- banner -------------------------------------------------------------
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#4a4a4a" }
                    GradientStop { position: 0.55; color: "#1c1c1c" }
                    GradientStop { position: 1.0; color: "#0a0a0a" }
                }
                // soft light streak, like the Vista banner's swirl
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.6; color: Qt.rgba(1, 1, 1, 0.10) }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }
                Image {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: 8
                    source: "file:///usr/share/plasma/shells/io.gitgud.catpswin56.desktop/contents/images/branding.png"
                }
            }
            // thin stripe under the banner
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 3
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#3a3a3a" }
                    GradientStop { position: 0.5; color: "#b8b8b8" }
                    GradientStop { position: 1.0; color: "#3a3a3a" }
                }
            }

            // --- body ---------------------------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 18
                Layout.leftMargin: 18
                Layout.rightMargin: 22
                spacing: 14

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    source: "computer"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    QQC2.Label {
                        text: "<u>W</u>hat do you want the computer to do?"
                        textFormat: Text.StyledText
                    }
                    QQC2.ComboBox {
                        id: choice
                        Layout.fillWidth: true
                        model: win.actions
                        textRole: "text"
                        focus: true
                        // The can* properties load asynchronously, so the list can
                        // change after startup: keep the selection by key
                        property string selectedKey: "shutdown"
                        currentIndex: Math.max(0, win.actions.findIndex(a => a.key === selectedKey))
                        onActivated: index => selectedKey = win.actions[index].key
                        Keys.onReturnPressed: ok.clicked()
                        Keys.onEnterPressed: ok.clicked()

                        // The KDE style draws a combo box's list as a flat, rounded
                        // QML menu that Kvantum never touches. Open a real QMenu
                        // instead (the dialog runs as a widgets app, so this is
                        // Kvantum's Vista menu, like every right-click menu), right
                        // under the box. The style's own popup stays empty and closed.
                        popup: T.Popup {
                            width: 0
                            height: 0
                            // the style reads popup.exit.running for its pressed look
                            enter: Transition {}
                            exit: Transition {}
                            onAboutToShow: Qt.callLater(() => {
                                close();
                                listMenu.minimumWidth = choice.width + 2 * menuAnchor.shadow;
                                listMenu.open(menuAnchor);
                            })
                        }
                        Item {
                            id: menuAnchor
                            // Kvantum's menu window has a margin for its shadow
                            // (menu_shadow_depth); line its frame up with the box
                            readonly property int shadow: 4
                            x: -shadow
                            y: choice.height - shadow
                        }
                        Platform.Menu {
                            id: listMenu
                            Instantiator {
                                model: win.actions
                                delegate: Platform.MenuItem {
                                    required property var modelData
                                    required property int index
                                    text: modelData.text
                                    onTriggered: {
                                        choice.selectedKey = modelData.key;
                                        choice.forceActiveFocus();
                                    }
                                }
                                onObjectAdded: (index, object) => listMenu.insertItem(index, object)
                                onObjectRemoved: (index, object) => listMenu.removeItem(object)
                            }
                        }
                    }
                    QQC2.Label {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(implicitHeight, 2 * fontMetrics.height)
                        Layout.topMargin: 2
                        wrapMode: Text.WordWrap
                        text: choice.currentIndex >= 0 ? win.actions[choice.currentIndex].desc : ""
                        FontMetrics { id: fontMetrics }
                    }
                }
            }
            Shortcut { sequence: "Alt+W"; onActivated: choice.forceActiveFocus() }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                Layout.topMargin: 14
                Layout.bottomMargin: 14
                Layout.rightMargin: 14
                spacing: 8

                QQC2.Button {
                    id: ok
                    text: "OK"
                    Layout.preferredWidth: 75
                    onClicked: if (choice.currentIndex >= 0) win.run(win.actions[choice.currentIndex].key)
                }
                QQC2.Button {
                    text: "&Cancel"
                    Layout.preferredWidth: 75
                    onClicked: Qt.quit()
                }
            }
        }
    }
}
