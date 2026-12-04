/*
 * Network gadget for the VistaThemePlasma Windows Sidebar, on a black glass
 * tile like System Monitor: the connection (wifi name and signal), download
 * and upload speed with a one-minute graph, and the ping to the router and to
 * the internet (1.1.1.1), coloured green / yellow / red. Clicking the speeds
 * row folds the graph away (or back); that's remembered.
 *
 * Data: Plasma's sensor system (ksystemstats) for speeds and wifi, and
 * ../code/ping.sh every 2 s for the default route and the two pings.
 */
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support
import org.kde.ksysguard.sensors as Sensors

PlasmoidItem {
    id: root

    // BEGIN GADGET STUFF (read by io.gitgud.catpswin56.sidebar)
    readonly property string plasmoidType: "Gadget"
    readonly property bool resizable: false
    signal requestSizeUpdate()
    // END GADGET STUFF

    readonly property int gadgetWidth: 130
    readonly property bool showGraph: Plasmoid.configuration.showGraph
    readonly property int graphHeight: 34
    readonly property int gadgetHeight: 12 + 20 + 16 + (showGraph ? graphHeight : 2) + 30

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"
    readonly property color downColor: "#4fd84a"
    readonly property color upColor: "#f0a43a"

    readonly property string pingCmd: "bash '" + decodeURIComponent(Qt.resolvedUrl("../code/ping.sh").toString().replace(/^file:\/\//, "")) + "'"

    // from ping.sh
    property string iface: ""
    property real routerMs: -1      // -1: no reply
    property real internetMs: -1
    property bool pinged: false

    // one sample a second for the graph, oldest first
    readonly property int samples: 60
    property var downHistory: []
    property var upHistory: []

    Sensors.Sensor { id: down; sensorId: "network/all/download"; updateRateLimit: 1000 }
    Sensors.Sensor { id: up; sensorId: "network/all/upload"; updateRateLimit: 1000 }
    Sensors.Sensor { id: ssid; sensorId: root.iface ? "network/" + root.iface + "/network" : "" }
    Sensors.Sensor { id: signal; sensorId: root.iface ? "network/" + root.iface + "/signal" : ""; updateRateLimit: 2000 }

    readonly property bool wifi: iface.startsWith("wl")
    readonly property string connectionName: !iface ? "Offline"
        : wifi ? (ssid.value || "Wi-Fi")
        : "Ethernet"

    function speed(bytes: real): string {
        const b = bytes || 0;
        if (b >= 1048576) return (b / 1048576).toFixed(b >= 10485760 ? 0 : 1) + " MB/s";
        if (b >= 1024) return Math.round(b / 1024) + " KB/s";
        return Math.round(b) + " B/s";
    }
    function pingText(ms: real): string {
        if (!root.pinged) return "...";
        return ms < 0 ? "no reply" : (ms < 10 ? ms.toFixed(1) : Math.round(ms)) + " ms";
    }
    function pingColor(ms: real): color {
        if (!root.pinged) return "#808080";
        return ms < 0 || ms >= 150 ? "#e8503a" : ms >= 60 ? "#e2c22a" : "#4fd84a";
    }

    function push(list: var, value: real): var {
        const l = list.slice(Math.max(0, list.length - root.samples + 1));
        l.push(value || 0);
        return l;
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            root.downHistory = root.push(root.downHistory, down.value);
            root.upHistory = root.push(root.upHistory, up.value);
        }
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            const kv = {};
            for (const line of data["stdout"].split("\n")) {
                const i = line.indexOf("=");
                if (i > 0) kv[line.slice(0, i)] = line.slice(i + 1);
            }
            root.iface = kv.iface || "";
            root.routerMs = kv.router ? parseFloat(kv.router) : -1;
            root.internetMs = kv.internet ? parseFloat(kv.internet) : -1;
            root.pinged = true;
        }
    }
    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: executable.connectSource(root.pingCmd)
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

            // connection and signal
            Item {
                width: parent.width
                height: 20

                Text {
                    anchors { left: parent.left; leftMargin: 5; right: bars.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    text: root.connectionName
                    elide: Text.ElideRight
                    font.family: root.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: root.iface ? "#ffffff" : "#b0ffffff"
                    style: Text.Raised
                    styleColor: "#80000000"
                }
                SignalBars {
                    id: bars
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    visible: root.wifi
                    percent: signal.value || 0
                }
            }

            // speeds (click: fold the graph away or back)
            Item {
                width: parent.width
                height: 16

                Rectangle {
                    anchors { fill: parent; leftMargin: 2; rightMargin: 2 }
                    radius: 3
                    visible: speedsMa.containsMouse
                    color: speedsMa.pressed ? "#30ffffff" : "#18ffffff"
                }
                MouseArea {
                    id: speedsMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Plasmoid.configuration.showGraph = !root.showGraph
                }
                // small white triangle: down when the graph is open, right when folded
                Canvas {
                    anchors.centerIn: parent
                    width: 7
                    height: 7
                    opacity: speedsMa.containsMouse ? 1 : 0.55
                    property bool open: root.showGraph
                    onOpenChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        ctx.fillStyle = "#ffffff";
                        ctx.beginPath();
                        if (open) {
                            ctx.moveTo(0, 1.5); ctx.lineTo(7, 1.5); ctx.lineTo(3.5, 5.5);
                        } else {
                            ctx.moveTo(1.5, 0); ctx.lineTo(5.5, 3.5); ctx.lineTo(1.5, 7);
                        }
                        ctx.closePath();
                        ctx.fill();
                    }
                }

                Text {
                    anchors { left: parent.left; leftMargin: 5; verticalCenter: parent.verticalCenter }
                    text: "↓ " + root.speed(down.value)
                    font.family: root.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    color: root.downColor
                }
                Text {
                    anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
                    text: "↑ " + root.speed(up.value)
                    font.family: root.fontFamily
                    font.pixelSize: 9
                    font.bold: true
                    color: root.upColor
                }
            }

            // the last minute
            Item {
                width: parent.width
                height: root.showGraph ? root.graphHeight : 2
                visible: root.showGraph

                Rectangle {
                    id: graphBox
                    anchors { fill: parent; leftMargin: 5; rightMargin: 5; topMargin: 1; bottomMargin: 5 }
                    radius: 2
                    border.color: "#c0000000"
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#101010" }
                        GradientStop { position: 1.0; color: "#2a2a2a" }
                    }

                    Canvas {
                        id: graph
                        anchors { fill: parent; margins: 1 }
                        property var downs: root.downHistory
                        property var ups: root.upHistory
                        onDownsChanged: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const w = width, h = height;
                            // faint grid
                            ctx.strokeStyle = "rgba(255,255,255,0.07)";
                            ctx.lineWidth = 1;
                            for (const f of [0.33, 0.66]) {
                                ctx.beginPath();
                                ctx.moveTo(0, Math.round(h * f) + 0.5);
                                ctx.lineTo(w, Math.round(h * f) + 0.5);
                                ctx.stroke();
                            }
                            const n = root.samples;
                            const top = Math.max(65536, ...downs, ...ups) * 1.15;
                            const x = i => w - (n - 1 - i) * (w / (n - 1));
                            const y = v => h - (v / top) * (h - 1);
                            const off = n - downs.length;

                            // download: filled area
                            if (downs.length > 1) {
                                ctx.beginPath();
                                ctx.moveTo(x(off), h);
                                downs.forEach((v, i) => ctx.lineTo(x(off + i), y(v)));
                                ctx.lineTo(x(n - 1), h);
                                ctx.closePath();
                                const g = ctx.createLinearGradient(0, 0, 0, h);
                                g.addColorStop(0, "rgba(79,216,74,0.65)");
                                g.addColorStop(1, "rgba(79,216,74,0.12)");
                                ctx.fillStyle = g;
                                ctx.fill();
                                ctx.beginPath();
                                downs.forEach((v, i) => i ? ctx.lineTo(x(off + i), y(v)) : ctx.moveTo(x(off), y(v)));
                                ctx.strokeStyle = "#8af086";
                                ctx.lineWidth = 1;
                                ctx.stroke();
                            }
                            // upload: line
                            const uoff = n - ups.length;
                            if (ups.length > 1) {
                                ctx.beginPath();
                                ups.forEach((v, i) => i ? ctx.lineTo(x(uoff + i), y(v)) : ctx.moveTo(x(uoff), y(v)));
                                ctx.strokeStyle = "#f0a43a";
                                ctx.lineWidth = 1.2;
                                ctx.stroke();
                            }
                        }
                    }
                }
            }

            // ping
            Item {
                width: parent.width
                height: 30

                Rectangle {
                    anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
                    height: 1
                    color: "#30ffffff"
                }
                PingCell {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: parent.width / 2
                    label: "Router"
                    ms: root.routerMs
                }
                PingCell {
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
                    width: parent.width / 2
                    label: "Internet"
                    ms: root.internetMs
                }
            }
        }
    }

    // a glossy status light, a label and the round trip
    component PingCell: Item {
        id: cell
        property string label
        property real ms: -1

        Rectangle {
            id: light
            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
            width: 9
            height: 9
            radius: 4.5
            border.color: "#a0000000"
            readonly property color base: root.pingColor(cell.ms)
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.lighter(light.base, 1.6) }
                GradientStop { position: 1.0; color: light.base }
            }
        }
        Text {
            id: name
            anchors { left: light.right; leftMargin: 5; right: parent.right; top: parent.top; topMargin: 4 }
            text: cell.label
            font.family: root.fontFamily
            font.pixelSize: 9
            color: "#b0ffffff"
        }
        Text {
            anchors { left: name.left; right: parent.right; top: name.bottom; topMargin: -1 }
            text: root.pingText(cell.ms)
            elide: Text.ElideRight
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: "#ffffff"
        }
    }

    // four rising bars, lit up to the signal strength
    component SignalBars: Row {
        id: sb
        property real percent: 0
        readonly property int lit: percent <= 0 ? 0 : Math.min(4, Math.ceil(percent / 25))
        spacing: 1
        Repeater {
            model: 4
            Rectangle {
                required property int index
                anchors.bottom: parent.bottom
                width: 3
                height: 4 + index * 2
                radius: 1
                border.color: "#a0000000"
                color: index < sb.lit ? (sb.lit <= 1 ? "#e8503a" : sb.lit === 2 ? "#e2c22a" : "#4fd84a") : "#40ffffff"
            }
        }
        // height for the Row (bars align to its bottom)
        height: 10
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
