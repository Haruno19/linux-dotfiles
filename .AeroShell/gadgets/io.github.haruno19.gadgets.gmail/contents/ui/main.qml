/*
 * Gmail gadget for the VistaThemePlasma Windows Sidebar: the newest mails in
 * the inbox (at most 5), subject over sender, unread ones in bold. Click one
 * to open it in Vista Mail if that's installed, else in Gmail in the default
 * browser. A status bar at the bottom has the unread count and a refresh
 * button. Read-only: nothing is marked as read.
 *
 * Data: ../code/unread.py every 2 minutes (IMAP with Vista Mail's app password,
 * or the one in ~/.config/gmail-gadget/credentials).
 */
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // BEGIN GADGET STUFF (read by io.gitgud.catpswin56.sidebar)
    readonly property string plasmoidType: "Gadget"
    readonly property bool resizable: false
    signal requestSizeUpdate()
    // END GADGET STUFF

    readonly property int gadgetWidth: 130
    readonly property int rowHeight: 30
    readonly property int statusHeight: 22
    readonly property int gadgetHeight: 12 + Math.max(1, mails.length) * rowHeight + statusHeight

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    readonly property string fetchCmd: "python3 -I '" + decodeURIComponent(Qt.resolvedUrl("../code/unread.py").toString().replace(/^file:\/\//, "")) + "'"

    // [{ subject, from, unread, url, gmid }], newest first
    property var mails: []
    property int unread: 0
    property bool loaded: false
    property bool checking: false
    property string error: ""

    function refresh(): void {
        checking = true;
        executable.connectSource(fetchCmd);
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            let r;
            try {
                r = JSON.parse(data["stdout"]);
            } catch (e) {
                r = { ok: false, error: "No data" };
            }
            root.loaded = true;
            root.checking = false;
            if (r.ok) {
                root.error = "";
                root.mails = r.mails;
                root.unread = r.unread;
            } else {
                // keep the last list on a hiccup (offline etc.), say why if empty
                root.error = r.error;
                if (r.error === "No credentials" || r.error === "Sign-in failed")
                    root.mails = [];
            }
        }
    }

    Timer {
        interval: 120000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    // after opening a mail, check again soon so it drops off once read
    Timer {
        id: soonTimer
        interval: 45000
        onTriggered: root.refresh()
    }

    // Vista Mail when it's installed (--open with Gmail's message id, or just
    // the app for the inbox), else the Gmail page in the browser. Whether it's
    // installed is checked at each click: exit 3 means no.
    readonly property string appCmd: 'exe=$(command -v vista-mail || echo "$HOME/.local/bin/vista-mail"); '
                                     + '[ -x "$exe" ] || exit 3; setsid -f "$exe"'
    property var fallbackUrls: ({})

    function open(url: string, gmid: string): void {
        if (!/^[0-9]+$/.test(gmid))      // it goes into a shell command
            gmid = "";
        const cmd = appCmd + (gmid ? " --open " + gmid : "") + " >/dev/null 2>&1";
        fallbackUrls[cmd] = url;
        launcher.connectSource(cmd);
    }

    P5Support.DataSource {
        id: launcher
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const url = root.fallbackUrls[source];
            delete root.fallbackUrls[source];
            if (data["exit code"] === 3 && url) {
                Qt.openUrlExternally(url);
                soonTimer.interval = 45000;     // the browser marks it read when the page loads
            } else {
                soonTimer.interval = 8000;      // Vista Mail marks it read right away
            }
            soonTimer.restart();
        }
    }

    fullRepresentation: Item {
        implicitWidth: root.gadgetWidth
        implicitHeight: root.gadgetHeight

        GlassTile {
            id: tile
            anchors.fill: parent
            anchors.margins: 3
        }

        Column {
            anchors { left: tile.left; right: tile.right; top: tile.top; margins: 3 }

            Repeater {
                model: root.mails

                Item {
                    id: row
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: root.rowHeight

                    Rectangle {
                        visible: row.index > 0
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
                        height: 1
                        color: "#30ffffff"
                    }

                    // hover highlight
                    Rectangle {
                        anchors { fill: parent; topMargin: 1 }
                        radius: 3
                        visible: ma.containsMouse
                        color: ma.pressed ? "#30ffffff" : "#18ffffff"
                    }

                    Text {
                        id: subject
                        anchors { left: parent.left; leftMargin: 6; right: parent.right; rightMargin: 4; top: parent.top; topMargin: 2 }
                        text: row.modelData.subject
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.bold: row.modelData.unread
                        color: row.modelData.unread ? "#ffffff" : "#d8ffffff"
                        style: Text.Raised
                        styleColor: "#80000000"
                    }
                    Text {
                        anchors { left: subject.left; right: subject.right; top: subject.bottom; topMargin: -1 }
                        text: row.modelData.from
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        color: "#b0ffffff"
                    }

                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.open(row.modelData.url, row.modelData.gmid || "")
                    }
                }
            }

            Text {
                visible: root.mails.length === 0
                width: parent.width
                height: root.rowHeight
                leftPadding: 6
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: !root.loaded ? "Checking mail..."
                    : root.error === "No credentials" ? "Not set up (see README)"
                    : root.error === "Sign-in failed" ? "Sign-in failed"
                    : root.error !== "" ? "Can't reach Gmail"
                    : "Inbox is empty"
                font.family: root.fontFamily
                font.pixelSize: 11
                color: "#b0ffffff"

                MouseArea {
                    anchors.fill: parent
                    enabled: root.loaded && root.error === ""
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.open("https://mail.google.com/mail/", "")
                }
            }
        }

        // status bar: unread count on the left, refresh on the right
        Item {
            anchors { left: tile.left; right: tile.right; bottom: tile.bottom; margins: 1 }
            height: root.statusHeight

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 1
                color: "#50000000"
            }
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 1 }
                height: 1
                color: "#20ffffff"
            }

            Text {
                anchors { left: parent.left; leftMargin: 8; right: refreshButton.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                text: !root.loaded ? ""
                    : root.error !== "" && root.mails.length > 0 ? "Offline"
                    : root.error !== "" ? ""
                    : root.unread === 0 ? "No unread mail"
                    : root.unread === 1 ? "1 unread" : root.unread + " unread"
                elide: Text.ElideRight
                font.family: root.fontFamily
                font.pixelSize: 10
                font.bold: root.unread > 0 && root.error === ""
                color: "#c0ffffff"
            }

            GlassButton {
                id: refreshButton
                anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                enabled: !root.checking
                onClicked: root.refresh()
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    source: "view-refresh"
                }
            }
        }
    }

    // small glass button (same as the Updates gadget's)
    component GlassButton: Rectangle {
        id: btn
        signal clicked()
        width: 20
        height: 17
        radius: 3
        opacity: enabled ? 1 : 0.6
        border.color: "#d0000000"
        gradient: Gradient {
            GradientStop { position: 0.0; color: ma.pressed ? "#3a3a3a" : (ma.containsMouse ? "#7a7a7a" : "#5c5c5c") }
            GradientStop { position: 0.49; color: ma.pressed ? "#2a2a2a" : (ma.containsMouse ? "#4a4a4a" : "#363636") }
            GradientStop { position: 0.5; color: ma.pressed ? "#141414" : "#1c1c1c" }
            GradientStop { position: 1.0; color: ma.pressed ? "#262626" : "#2e2e2e" }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 2
            color: "transparent"
            border.color: "#40ffffff"
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            enabled: btn.enabled
            onClicked: btn.clicked()
        }
    }

    // the black glass tile
    component GlassTile: Rectangle {
        radius: 5
        border.color: "#e0000000"
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#4a4d52" }
            GradientStop { position: 1.0; color: "#121315" }
        }

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#b0000000"
            shadowBlur: 0.35
            shadowVerticalOffset: 1
        }

        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
            height: Math.min(26, parent.height / 2)
            radius: 4
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#40ffffff" }
                GradientStop { position: 1.0; color: "#08ffffff" }
            }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 4
            color: "transparent"
            border.color: "#38ffffff"
        }
    }
}
