/*
 * Device Battery gadget for the VistaThemePlasma Windows Sidebar: the battery
 * level of Bluetooth (and other wireless) devices, e.g. a Magic Trackpad or
 * headphones, on a black glass tile in the style of the Vista gadgets.
 *
 * Data: Plasma's own battery model (the one its battery applet uses: Solid
 * and UPower, HID devices like the trackpad and bluez ones like headphones),
 * without the batteries that power the computer. It follows devices that
 * disconnect and come back (the old powermanagement-engine version lost them).
 */
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.private.battery
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels

PlasmoidItem {
    id: root

    // BEGIN GADGET STUFF (read by io.gitgud.catpswin56.sidebar)
    readonly property string plasmoidType: "Gadget"
    readonly property bool resizable: false
    signal requestSizeUpdate()
    // END GADGET STUFF

    readonly property int gadgetWidth: 130
    readonly property int rowHeight: 34
    readonly property int gadgetHeight: 12 + Math.max(1, devices.count) * rowHeight

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    // peripherals only, by name
    KItemModels.KSortFilterProxyModel {
        id: devices
        sourceModel: BatteryControlModel { id: batteries }
        filterRowCallback: (row, parent) => {
            const m = sourceModel;
            return !m.data(m.index(row, 0, parent), m.KItemModels.KRoleNames.role("IsPowerSupply"));
        }
        sortRoleName: "PrettyName"
    }

    function iconFor(type: string): string {
        switch (type) {
        case "Touchpad": return "input-touchpad";
        case "Mouse": return "input-mouse";
        case "Keyboard":
        case "KeyboardMouse": return "input-keyboard";
        case "Headset":
        case "Headphones": return "audio-headset";
        case "Speakers": return "audio-speakers";
        case "GamingInput": return "input-gaming";
        case "Phone": return "phone";
        case "Tablet": return "input-tablet";
        case "Pen": return "input-tablet";
        default: return "bluetooth";
        }
    }

    // "Apple Inc. Magic Trackpad" -> "Magic Trackpad"
    function shortName(name: string): string {
        return name.replace(/^\S+(\s+(Inc|Corp|Co|Ltd|GmbH|LLC)\.?,?)\s+/, "").trim() || name;
    }

    fullRepresentation: Item {
        implicitWidth: root.gadgetWidth
        implicitHeight: root.gadgetHeight

        // the black glass tile
        Rectangle {
            id: tile
            anchors.fill: parent
            anchors.margins: 3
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

            // gloss on the top half
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
                height: Math.min(26, parent.height / 2)
                radius: 4
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#40ffffff" }
                    GradientStop { position: 1.0; color: "#08ffffff" }
                }
            }
            // light inner edge
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 4
                color: "transparent"
                border.color: "#38ffffff"
            }
        }

        Column {
            anchors { fill: tile; margins: 3 }

            Repeater {
                model: devices

                Item {
                    id: row
                    required property int index
                    required property var model     // roles: PrettyName, Percent, Type, ChargeState
                    width: parent.width
                    height: root.rowHeight

                    // thin divider between devices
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
                        source: root.iconFor(row.model.Type)
                    }

                    Text {
                        id: label
                        anchors { left: icon.right; leftMargin: 5; right: parent.right; rightMargin: 4; top: parent.top; topMargin: 4 }
                        text: root.shortName(row.model.PrettyName)
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        color: "#ffffff"
                        style: Text.Raised
                        styleColor: "#80000000"
                    }

                    BatteryBar {
                        id: bar
                        anchors { left: label.left; top: label.bottom; topMargin: 3 }
                        width: 58
                        height: 9
                        percent: row.model.Percent
                    }

                    Text {
                        // 0% on a connected device means it hasn't sent a reading yet
                        // (the kernel starts every new connection at 0, status Unknown;
                        // the Magic Trackpad reports a while after it connects)
                        readonly property bool noReading: row.model.Percent <= 0 && row.model.ChargeState !== BatteryControlModel.Charging
                        anchors { left: bar.right; leftMargin: 5; verticalCenter: bar.verticalCenter }
                        text: noReading ? "—" : (row.model.ChargeState === BatteryControlModel.Charging ? "⚡" : "") + row.model.Percent + "%"
                        font.family: root.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        color: noReading ? "#b0ffffff" : "#ffffff"
                    }
                }
            }

            // nothing connected
            Item {
                visible: devices.count === 0
                width: parent.width
                height: root.rowHeight

                Kirigami.Icon {
                    id: btIcon
                    anchors { left: parent.left; leftMargin: 3; verticalCenter: parent.verticalCenter }
                    width: 24
                    height: 24
                    source: "bluetooth"
                    opacity: 0.5
                }
                Text {
                    anchors { left: btIcon.right; leftMargin: 5; right: parent.right; verticalCenter: parent.verticalCenter }
                    text: i18n("No devices")
                    elide: Text.ElideRight
                    font.family: root.fontFamily
                    font.pixelSize: 11
                    color: "#b0ffffff"
                }
            }
        }
    }

    // Vista style meter: sunken track, glossy fill (green, yellow when low, red when critical)
    component BatteryBar: Rectangle {
        id: track
        property int percent: 0
        radius: 2
        border.color: "#c0000000"
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1a1a1a" }
            GradientStop { position: 1.0; color: "#3a3a3a" }
        }

        readonly property color base: percent <= 15 ? "#d83a2a" : (percent <= 30 ? "#e2c22a" : "#3fbf3a")

        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 1 }
            width: Math.max(0, (parent.width - 2) * Math.min(100, track.percent) / 100)
            radius: 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.lighter(track.base, 1.55) }
                GradientStop { position: 0.45; color: Qt.lighter(track.base, 1.15) }
                GradientStop { position: 0.5; color: track.base }
                GradientStop { position: 1.0; color: Qt.darker(track.base, 1.25) }
            }
            Behavior on width { NumberAnimation { duration: 400 } }
        }
    }
}
