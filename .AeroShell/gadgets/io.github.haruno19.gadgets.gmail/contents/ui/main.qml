/*
 * Gmail gadget for the VistaThemePlasma Windows Sidebar: the newest unread
 * mails in the inbox (at most 5), subject over sender. Click one to open it
 * in Gmail in the default browser. Read-only: nothing is marked as read.
 *
 * Data: ../code/unread.py every 2 minutes (IMAP with an app password from
 * ~/.config/gmail-gadget/credentials).
 */
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root

    // BEGIN GADGET STUFF (read by io.gitgud.catpswin56.sidebar)
    readonly property string plasmoidType: "Gadget"
    readonly property bool resizable: false
    signal requestSizeUpdate()
    // END GADGET STUFF

    readonly property int gadgetWidth: 130
    readonly property int rowHeight: 30
    readonly property int gadgetHeight: 12 + Math.max(1, mails.length) * rowHeight

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    readonly property string fetchCmd: "python3 -I '" + decodeURIComponent(Qt.resolvedUrl("../code/unread.py").toString().replace(/^file:\/\//, "")) + "'"

    // [{ subject, from, url }]
    property var mails: []
    property bool loaded: false
    property string error: ""

    function refresh(): void {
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
            if (r.ok) {
                root.error = "";
                root.mails = r.mails;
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

    function open(url: string): void {
        Qt.openUrlExternally(url);
        soonTimer.restart();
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
            anchors { fill: tile; margins: 3 }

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
                        font.bold: true
                        color: "#ffffff"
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
                        onClicked: root.open(row.modelData.url)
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
                    : "No unread mail"
                font.family: root.fontFamily
                font.pixelSize: 11
                color: "#b0ffffff"

                MouseArea {
                    anchors.fill: parent
                    enabled: root.loaded && root.error === ""
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.open("https://mail.google.com/mail/")
                }
            }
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
