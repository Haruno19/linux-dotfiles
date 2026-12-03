/*
 * Disks gadget for the VistaThemePlasma Windows Sidebar: every mounted disk
 * (/, /mnt/NVME, /mnt/SSD, USB drives when plugged in...) with its free space
 * and a meter, on a black glass tile like the other gadgets. Click a disk to
 * open it in the file manager.
 *
 * Data: `lsblk` every 30 s (filesystems on real block devices; /boot and swap
 * left out). Used = what df shows: used / (used + available).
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
    readonly property int rowHeight: 34
    readonly property int gadgetHeight: 12 + Math.max(1, disks.length) * rowHeight

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    readonly property string listCmd: "lsblk --json --list --bytes -o PATH,PKNAME,LABEL,FSTYPE,MOUNTPOINT,FSUSED,FSAVAIL,TRAN,HOTPLUG"

    // [{ name, mount, used, avail, percent, icon }]
    property var disks: []

    function size(bytes: real): string {
        const gb = bytes / 1e9;
        if (gb >= 1000)
            return (gb / 1000).toFixed(1) + " TB";
        if (gb >= 100)
            return Math.round(gb) + " GB";
        if (gb >= 1)
            return gb.toFixed(1) + " GB";
        return Math.round(bytes / 1e6) + " MB";
    }

    function parse(stdout: string): void {
        let devices;
        try {
            devices = JSON.parse(stdout).blockdevices;
        } catch (e) {
            return;
        }
        const byName = {};
        for (const d of devices)
            byName[d.path.replace(/^\/dev\//, "")] = d;

        const out = [];
        for (const d of devices) {
            const mount = d.mountpoint;
            if (!mount || !mount.startsWith("/") || mount.startsWith("/boot") || d.fsused === null)
                continue;
            const parent = d.pkname ? byName[d.pkname] : null;
            const usb = d.tran === "usb" || (parent && parent.tran === "usb");
            const hotplug = d.hotplug || (parent && parent.hotplug);
            const used = Number(d.fsused), avail = Number(d.fsavail);
            out.push({
                name: mount === "/" ? "System" : (d.label || mount.split("/").pop()),
                mount: mount,
                avail: avail,
                percent: used + avail > 0 ? 100 * used / (used + avail) : 0,
                icon: usb || hotplug ? "drive-removable-media-usb" : "drive-harddisk"
            });
        }
        // the system disk first, then by name
        out.sort((a, b) => (b.mount === "/") - (a.mount === "/") || a.name.localeCompare(b.name));
        disks = out;
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.listCmd && data["exit code"] === 0)
                root.parse(data["stdout"]);
            disconnectSource(source);
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: executable.connectSource(root.listCmd)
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
                model: root.disks

                Item {
                    id: row
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: root.rowHeight

                    // hover highlight; click opens the disk
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: 3
                        visible: rowMa.containsMouse
                        color: rowMa.pressed ? "#20ffffff" : "#12ffffff"
                    }
                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.openUrlExternally("file://" + row.modelData.mount)
                    }

                    Rectangle {
                        visible: row.index > 0
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
                        height: 1
                        color: "#30ffffff"
                    }

                    Kirigami.Icon {
                        id: icon
                        anchors { left: parent.left; leftMargin: 3; verticalCenter: parent.verticalCenter }
                        width: 24
                        height: 24
                        source: row.modelData.icon
                    }

                    Text {
                        id: label
                        anchors { left: icon.right; leftMargin: 5; right: free.left; rightMargin: 3; top: parent.top; topMargin: 4 }
                        text: row.modelData.name
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        color: "#ffffff"
                        style: Text.Raised
                        styleColor: "#80000000"
                    }
                    Text {
                        id: free
                        anchors { right: parent.right; rightMargin: 5; baseline: label.baseline }
                        text: root.size(row.modelData.avail) + " free"
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        color: "#b8ffffff"
                    }

                    Meter {
                        anchors { left: label.left; right: parent.right; rightMargin: 5; top: label.bottom; topMargin: 3 }
                        height: 9
                        percent: row.modelData.percent
                    }
                }
            }

            Text {
                visible: root.disks.length === 0
                width: parent.width
                height: root.rowHeight
                leftPadding: 6
                verticalAlignment: Text.AlignVCenter
                text: "No disks"
                font.family: root.fontFamily
                font.pixelSize: 11
                color: "#b0ffffff"
            }
        }
    }

    // Vista style meter: green, yellow from 85% used, red from 95%
    component Meter: Rectangle {
        id: track
        property real percent: 0
        radius: 2
        border.color: "#c0000000"
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1a1a1a" }
            GradientStop { position: 1.0; color: "#3a3a3a" }
        }

        readonly property color base: percent >= 95 ? "#d83a2a" : (percent >= 85 ? "#e2c22a" : "#3fbf3a")

        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 1 }
            width: Math.max(0, (parent.width - 2) * Math.max(0, Math.min(100, track.percent)) / 100)
            radius: 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.lighter(track.base, 1.55) }
                GradientStop { position: 0.45; color: Qt.lighter(track.base, 1.15) }
                GradientStop { position: 0.5; color: track.base }
                GradientStop { position: 1.0; color: Qt.darker(track.base, 1.25) }
            }
            Behavior on width { NumberAnimation { duration: 600 } }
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
