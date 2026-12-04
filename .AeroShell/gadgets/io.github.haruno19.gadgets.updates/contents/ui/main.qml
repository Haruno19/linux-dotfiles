/*
 * Updates gadget for the VistaThemePlasma Windows Sidebar: pending pacman and
 * AUR updates, with the Plasma/Qt ones that ~/.AeroShell/update.sh holds back
 * marked as held. "Install" opens Ghostty on update.sh (the same as typing
 * `yay` without --auto: it asks before touching Plasma/Qt); ⟳ checks now.
 *
 * Data: ../code/check.sh (checkupdates + yay -Qua) every hour, 15 s after
 * login, and when the update terminal closes.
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
    readonly property int maxListed: 5
    readonly property int lineHeight: 13
    readonly property int listed: Math.min(maxListed, updates.length)
    readonly property int gadgetHeight: 12 + 34
                                        + (listed > 0 ? listed * lineHeight + 4 : 0)
                                        + (updates.length > maxListed ? lineHeight : 0)
                                        + (updates.length > 0 ? 24 : 0)

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    readonly property string checkCmd: "bash '" + decodeURIComponent(Qt.resolvedUrl("../code/check.sh").toString().replace(/^file:\/\//, "")) + "'"
    readonly property string updateCmd: "ghostty --gtk-single-instance=false --wait-after-command=true --title='Updates' -e \"$HOME/.AeroShell/update.sh\""

    // [{ kind: "R"|"H"|"A", name, version }], held ones last
    property var updates: []
    property string error: ""
    property bool checking: false
    property bool updating: false
    property date lastCheck

    readonly property int heldCount: updates.filter(u => u.kind === "H").length
    readonly property int aurCount: updates.filter(u => u.kind === "A").length
    readonly property int repoCount: updates.length - heldCount - aurCount

    function check(): void {
        if (checking)
            return;
        checking = true;
        executable.connectSource(checkCmd);
    }

    function parse(stdout: string): void {
        const out = [];
        let err = "";
        for (const line of stdout.split("\n")) {
            const f = line.trim().split(/\s+/);
            if (f[0] === "E")
                err = f.slice(1).join(" ");
            else if (f.length >= 4 && "RHA".includes(f[0]))
                out.push({ kind: f[0], name: f[1], version: f[3] });
        }
        const order = { R: 0, A: 1, H: 2 };
        out.sort((a, b) => order[a.kind] - order[b.kind] || a.name.localeCompare(b.name));
        updates = out;
        error = err;
        lastCheck = new Date();
        // offline: try again in 5 minutes
        if (err) {
            firstCheck.interval = 300000;
            firstCheck.restart();
        }
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.checkCmd) {
                root.parse(data["stdout"]);
                root.checking = false;
            } else if (source === root.updateCmd) {
                root.updating = false;
                root.check();
            }
            disconnectSource(source);
        }
    }

    // first check shortly after login (network up), then every hour
    Timer {
        id: firstCheck
        interval: 15000
        running: true
        onTriggered: root.check()
    }
    Timer {
        interval: 3600000
        running: true
        repeat: true
        onTriggered: root.check()
    }

    fullRepresentation: Item {
        implicitWidth: root.gadgetWidth
        implicitHeight: root.gadgetHeight

        GlassTile {
            id: tile
            anchors.fill: parent
            anchors.margins: 3
        }

        // summary
        Item {
            id: header
            anchors { left: tile.left; right: tile.right; top: tile.top; margins: 3 }
            height: 34

            Kirigami.Icon {
                id: icon
                anchors { left: parent.left; leftMargin: 3; verticalCenter: parent.verticalCenter }
                width: 24
                height: 24
                source: root.updates.length > 0 ? "software-update-available" : "system-software-update"
            }
            Text {
                id: title
                anchors { left: icon.right; leftMargin: 5; right: refreshButton.left; rightMargin: 3; top: parent.top; topMargin: 3 }
                text: root.lastCheck.getTime() > 0 || !root.checking
                      ? (root.lastCheck.getTime() > 0
                         ? (root.updates.length === 0 ? "Up to date"
                            : root.updates.length + (root.updates.length === 1 ? " update" : " updates"))
                         : "Not checked yet")
                      : "Checking..."
                elide: Text.ElideRight
                font.family: root.fontFamily
                font.pixelSize: 11
                font.bold: true
                color: "#ffffff"
                style: Text.Raised
                styleColor: "#80000000"
            }
            Text {
                anchors { left: title.left; right: refreshButton.left; rightMargin: 3; top: title.bottom; topMargin: -1 }
                text: {
                    if (root.checking) return "Checking...";
                    if (root.error) return root.error;
                    if (root.updates.length === 0)
                        return root.lastCheck.getTime() > 0 ? "Checked " + Qt.formatTime(root.lastCheck, Locale.ShortFormat) : "";
                    const parts = [];
                    if (root.repoCount) parts.push(root.repoCount + " official");
                    if (root.aurCount) parts.push(root.aurCount + " AUR");
                    if (root.heldCount) parts.push(root.heldCount + " held");
                    return parts.join(" · ");
                }
                elide: Text.ElideRight
                font.family: root.fontFamily
                font.pixelSize: 9
                color: root.error ? "#ffb0a0" : "#b0ffffff"
            }

            GlassButton {
                id: refreshButton
                anchors { right: parent.right; rightMargin: 2; top: parent.top; topMargin: 2 }
                enabled: !root.checking
                width: 20
                onClicked: root.check()
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    source: "view-refresh"
                }
            }
        }

        // the packages
        Column {
            id: list
            anchors { left: tile.left; right: tile.right; top: header.bottom; leftMargin: 8; rightMargin: 7 }
            visible: root.listed > 0

            Rectangle { width: parent.width; height: 1; color: "#30ffffff" }
            Item { width: 1; height: 3 }

            Repeater {
                model: root.updates.slice(0, root.maxListed)
                Item {
                    required property var modelData
                    width: list.width
                    height: root.lineHeight

                    Text {
                        id: pkg
                        anchors { left: parent.left; right: ver.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                        text: modelData.name
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        color: modelData.kind === "H" ? "#e2c46a" : "#e8ffffff"
                    }
                    Text {
                        id: ver
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: Math.min(implicitWidth, 52)
                        horizontalAlignment: Text.AlignRight
                        text: modelData.kind === "A" ? "AUR" : modelData.kind === "H" ? "held" : modelData.version.replace(/-\d+$/, "")
                        elide: Text.ElideLeft
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        color: "#90ffffff"
                    }
                }
            }
            Text {
                visible: root.updates.length > root.maxListed
                height: root.lineHeight
                verticalAlignment: Text.AlignVCenter
                text: "and " + (root.updates.length - root.maxListed) + " more"
                font.family: root.fontFamily
                font.pixelSize: 9
                font.italic: true
                color: "#90ffffff"
            }
        }

        // buttons
        Row {
            anchors { right: tile.right; bottom: tile.bottom; margins: 5 }
            spacing: 4

            GlassButton {
                visible: root.updates.length > 0
                enabled: !root.updating
                text: root.updating ? "Updating..." : "Install"
                onClicked: {
                    root.updating = true;
                    executable.connectSource(root.updateCmd);
                }
            }
        }
    }

    component GlassButton: Rectangle {
        id: btn
        property alias text: label.text
        signal clicked()
        width: Math.max(20, label.implicitWidth + 14)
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
        Text {
            id: label
            anchors.centerIn: parent
            font.family: root.fontFamily
            font.pixelSize: 10
            color: "#ffffff"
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
