/*
 * System Monitor gadget for the VistaThemePlasma Windows Sidebar: CPU, RAM, GPU
 * and video memory on a black glass tile, like the Device Battery gadget.
 *
 * Data: Plasma's sensor system (ksystemstats, the same as System Monitor), so
 * nothing is polled by hand. GPU = gpu0, the RX 5700 XT.
 */
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.ksysguard.sensors as Sensors

PlasmoidItem {
    id: root

    // BEGIN GADGET STUFF (read by io.gitgud.catpswin56.sidebar)
    readonly property string plasmoidType: "Gadget"
    readonly property bool resizable: false
    signal requestSizeUpdate()
    // END GADGET STUFF

    readonly property int gadgetWidth: 130
    readonly property int rowHeight: 30
    readonly property int gadgetHeight: 12 + 4 * rowHeight

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    component Probe: Sensors.Sensor { updateRateLimit: 1500 }

    Probe { id: cpuUsage; sensorId: "cpu/all/usage" }
    Probe { id: cpuTemp; sensorId: "cpu/all/maximumTemperature" }
    Probe { id: ramPercent; sensorId: "memory/physical/usedPercent" }
    Probe { id: ramUsed; sensorId: "memory/physical/used" }
    Probe { id: ramTotal; sensorId: "memory/physical/total" }
    Probe { id: gpuUsage; sensorId: "gpu/gpu0/usage" }
    Probe { id: gpuTemp; sensorId: "gpu/gpu0/temperature" }
    Probe { id: vramPercent; sensorId: "gpu/gpu0/usedPercent" }
    Probe { id: vramUsed; sensorId: "gpu/gpu0/usedVram" }
    Probe { id: vramTotal; sensorId: "gpu/gpu0/totalVram" }

    function gb(bytes: var): string {
        return ((bytes || 0) / 1073741824).toFixed(1);
    }
    function temp(sensor: var): string {
        return sensor.value > 0 ? Math.round(sensor.value) + " °C" : "";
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

            MeterRow { label: "CPU"; percent: cpuUsage.value || 0; detail: root.temp(cpuTemp) }
            MeterRow {
                label: "RAM"; percent: ramPercent.value || 0; divider: true
                detail: root.gb(ramUsed.value) + " / " + root.gb(ramTotal.value) + " GB"
            }
            MeterRow { label: "GPU"; percent: gpuUsage.value || 0; detail: root.temp(gpuTemp); divider: true }
            MeterRow {
                label: "VRAM"; percent: vramPercent.value || 0; divider: true
                detail: root.gb(vramUsed.value) + " / " + root.gb(vramTotal.value) + " GB"
            }
        }
    }

    // one line: label, percentage and detail, meter below
    component MeterRow: Item {
        id: row
        property string label
        property real percent: 0
        property string detail
        property bool divider: false
        width: parent.width
        height: root.rowHeight

        Rectangle {
            visible: row.divider
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
            height: 1
            color: "#30ffffff"
        }

        Text {
            id: name
            anchors { left: parent.left; leftMargin: 5; top: parent.top; topMargin: 3 }
            text: row.label
            font.family: root.fontFamily
            font.pixelSize: 10
            font.bold: true
            color: "#ffffff"
            style: Text.Raised
            styleColor: "#80000000"
        }
        Text {
            anchors { left: name.right; leftMargin: 4; baseline: name.baseline }
            text: Math.round(row.percent) + "%"
            font.family: root.fontFamily
            font.pixelSize: 10
            color: "#ffffff"
        }
        Text {
            anchors { right: parent.right; rightMargin: 5; baseline: name.baseline }
            text: row.detail
            font.family: root.fontFamily
            font.pixelSize: 9
            color: "#b8ffffff"
        }

        Meter {
            anchors { left: parent.left; right: parent.right; leftMargin: 5; rightMargin: 5; bottom: parent.bottom; bottomMargin: 5 }
            height: 8
            percent: row.percent
        }
    }

    // Vista style meter: green, yellow from 75%, red from 90%
    component Meter: Rectangle {
        id: track
        property real percent: 0
        radius: 2
        border.color: "#c0000000"
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1a1a1a" }
            GradientStop { position: 1.0; color: "#3a3a3a" }
        }

        readonly property color base: percent >= 90 ? "#d83a2a" : (percent >= 75 ? "#e2c22a" : "#3fbf3a")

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
