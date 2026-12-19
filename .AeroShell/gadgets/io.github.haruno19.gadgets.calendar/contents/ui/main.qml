/*
 * Calendar gadget for the VistaThemePlasma Windows Sidebar, in the style of the
 * Windows 7 calendar gadget (drawn in QML, no Microsoft artwork). Two views on
 * a paper page; the gadget remembers which one was open.
 *
 * Month view
 *   arrows / mouse wheel   previous or next month
 *   click the title        open Vista Calendar at that month
 *   click a day            that day in the day view
 * Day view
 *   arrows / mouse wheel   previous or next day
 *   click the weekday bar  open Vista Calendar at that day
 *   click the page         the month view of that day's month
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
    readonly property int gadgetHeight: 136

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"
    readonly property color inkColor: "#2a2a2a"     // titles, day numbers
    readonly property color dimColor: "#a6a6a6"     // days of the other months
    readonly property color labelColor: "#707070"   // weekday initials, captions

    property date today: new Date()
    // first day of the month in the month view
    property date shown: new Date(today.getFullYear(), today.getMonth(), 1)
    // the day in the day view
    property date day: new Date(today.getFullYear(), today.getMonth(), today.getDate())

    readonly property bool dayView: Plasmoid.configuration.dayView

    readonly property bool showingCurrentMonth: shown.getFullYear() === today.getFullYear()
                                                && shown.getMonth() === today.getMonth()
    readonly property bool showingToday: day.toDateString() === today.toDateString()

    function moveMonth(delta: int): void {
        shown = new Date(shown.getFullYear(), shown.getMonth() + delta, 1);
    }
    function moveDay(delta: int): void {
        day = new Date(day.getFullYear(), day.getMonth(), day.getDate() + delta);
    }
    function openDay(date: date): void {
        day = new Date(date.getFullYear(), date.getMonth(), date.getDate());
        Plasmoid.configuration.dayView = true;
    }
    function openMonth(): void {
        shown = new Date(day.getFullYear(), day.getMonth(), 1);
        Plasmoid.configuration.dayView = false;
    }

    // Vista Calendar (~/Code/GitHub/Vista-Calendar, installed in ~/.local/bin).
    // A running window is reused: it just moves to the date.
    // one step per wheel notch or per touchpad swipe, either axis (up/left = back)
    property real wheelAcc: 0
    property bool wheelSwipeUsed: false
    property double wheelLast: 0
    function wheelStep(wheel) {
        const d = wheel.angleDelta
        const delta = Math.abs(d.x) > Math.abs(d.y) ? d.x : d.y
        const now = Date.now()
        if (now - wheelLast > 250) { wheelAcc = 0; wheelSwipeUsed = false }
        wheelLast = now
        const touchpad = wheel.pixelDelta.x !== 0 || wheel.pixelDelta.y !== 0
        if (touchpad && wheelSwipeUsed)
            return 0
        wheelAcc += delta
        if (Math.abs(wheelAcc) < (touchpad ? 160 : 120))
            return 0
        const step = wheelAcc > 0 ? -1 : 1
        wheelAcc = 0
        wheelSwipeUsed = touchpad
        return step
    }

    function openApp(date: date, view: string): void {
        const iso = date.getFullYear() + "-" + String(date.getMonth() + 1).padStart(2, "0")
                    + "-" + String(date.getDate()).padStart(2, "0");
        launcher.connectSource("setsid -f \"$HOME/.local/bin/vista-calendar\" --date " + iso
                               + " --view " + view + " >/dev/null 2>&1");
    }

    P5Support.DataSource {
        id: launcher
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => disconnectSource(source)
    }

    readonly property int firstDay: 1                       // the week starts on Monday (0 = Sunday)

    // the 42 dates of the grid: the shown month, padded with the days around it
    readonly property var cells: {
        const lead = (shown.getDay() - root.firstDay + 7) % 7;
        const out = [];
        for (let i = 0; i < 42; i++)
            out.push(new Date(shown.getFullYear(), shown.getMonth(), 1 - lead + i));
        return out;
    }

    // Keep "today" right across midnight and after a resume from sleep
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            const now = new Date();
            if (now.toDateString() !== root.today.toDateString()) {
                const wasCurrentMonth = root.showingCurrentMonth;
                const wasToday = root.showingToday;
                root.today = now;
                if (wasCurrentMonth)
                    root.shown = new Date(now.getFullYear(), now.getMonth(), 1);
                if (wasToday)
                    root.day = new Date(now.getFullYear(), now.getMonth(), now.getDate());
            }
        }
    }

    fullRepresentation: Item {
        implicitWidth: root.gadgetWidth
        implicitHeight: root.gadgetHeight

        // the page
        Rectangle {
            id: page
            anchors.fill: parent
            anchors.margins: 3
            radius: 4
            border.color: "#7d7d7d"
            border.width: 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#ffffff" }
                GradientStop { position: 0.55; color: "#f7f7f7" }
                GradientStop { position: 1.0; color: "#e4e6e9" }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#99000000"
                shadowBlur: 0.35
                shadowVerticalOffset: 1
                shadowHorizontalOffset: 0
            }

            // inner light edge
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 3
                color: "transparent"
                border.color: "#c8ffffff"
                border.width: 1
            }
        }

        // ---------------------------------------------------------- month view
        Item {
            id: monthView
            anchors.fill: page
            visible: opacity > 0
            opacity: root.dayView ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 150 } }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => { const s = root.wheelStep(wheel); if (s) root.moveMonth(s) }
            }

            // month title and arrows
            Item {
                id: header
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 4 }
                height: 20

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openApp(root.showingCurrentMonth ? root.today : root.shown, "month")
                }

                Arrow { anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter } pointsLeft: true; onClicked: root.moveMonth(-1) }
                Arrow { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } pointsLeft: false; onClicked: root.moveMonth(1) }

                Text {
                    anchors.centerIn: parent
                    text: Qt.locale().standaloneMonthName(root.shown.getMonth(), Locale.LongFormat) + " " + root.shown.getFullYear()
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    color: titleMa.containsMouse && !root.showingCurrentMonth ? "#000000" : root.inkColor
                    font.underline: titleMa.containsMouse && !root.showingCurrentMonth

                    MouseArea {
                        id: titleMa
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openApp(root.showingCurrentMonth ? root.today : root.shown, "month")
                    }
                }
            }

            // separator under the title
            Rectangle {
                id: rule
                anchors { left: parent.left; right: parent.right; top: header.bottom; leftMargin: 7; rightMargin: 7; topMargin: 2 }
                height: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#00b4b4b4" }
                    GradientStop { position: 0.5; color: "#ffb4b4b4" }
                    GradientStop { position: 1.0; color: "#00b4b4b4" }
                }
            }

            Grid {
                id: grid
                anchors { horizontalCenter: parent.horizontalCenter; top: rule.bottom; topMargin: 2 }
                columns: 7
                // the page's whole width (the sidebar stretches gadgets past 130 px),
                // minus a small margin on each side
                readonly property real cellW: (page.width - 8) / 7
                readonly property int cellH: 14

                // weekday initials
                Repeater {
                    model: 7
                    Text {
                        required property int index
                        width: grid.cellW
                        height: grid.cellH
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: Qt.locale().dayName((root.firstDay + index) % 7, Locale.NarrowFormat)
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        color: root.labelColor
                    }
                }

                // the days
                Repeater {
                    model: root.cells
                    Item {
                        id: cell
                        required property var modelData
                        readonly property bool inMonth: modelData.getMonth() === root.shown.getMonth()
                        readonly property bool isToday: modelData.toDateString() === root.today.toDateString()
                        width: grid.cellW
                        height: grid.cellH

                        // hover
                        Rectangle {
                            visible: cellMa.containsMouse && !cell.isToday
                            anchors.fill: parent
                            anchors.margins: 0.5
                            radius: 2
                            color: "#14000000"
                            border.color: "#30000000"
                        }

                        // today: a small black glass tile
                        GlassTile {
                            visible: cell.isToday
                            anchors.fill: parent
                            anchors.margins: 0.5
                            radius: 2
                        }

                        Text {
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: cell.modelData.getDate()
                            font.family: root.fontFamily
                            font.pixelSize: 10
                            font.bold: cell.isToday
                            color: cell.isToday ? "#ffffff" : (cell.inMonth ? root.inkColor : root.dimColor)
                        }

                        MouseArea {
                            id: cellMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openDay(cell.modelData)
                        }
                    }
                }
            }
        }

        // ------------------------------------------------------------ day view
        Item {
            id: dayView
            anchors.fill: page
            visible: opacity > 0
            opacity: root.dayView ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 150 } }

            // the page itself: back to the month
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openMonth()
                onWheel: wheel => { const s = root.wheelStep(wheel); if (s) root.moveDay(s) }
            }

            // weekday bar
            GlassTile {
                id: band
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 2 }
                height: 22
                radius: 3

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openApp(root.day, "day")
                }

                Arrow { anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter } pointsLeft: true; light: true; onClicked: root.moveDay(-1) }
                Arrow { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } pointsLeft: false; light: true; onClicked: root.moveDay(1) }

                Text {
                    anchors.centerIn: parent
                    text: Qt.locale().standaloneDayName(root.day.getDay(), Locale.LongFormat)
                    font.family: root.fontFamily
                    font.pixelSize: 12
                    font.bold: true
                    font.underline: bandMa.containsMouse && !root.showingToday
                    color: "#ffffff"
                    style: Text.Raised
                    styleColor: "#80000000"

                    MouseArea {
                        id: bandMa
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openApp(root.day, "day")
                    }
                }
            }

            // the date, large
            Text {
                id: bigDate
                anchors { horizontalCenter: parent.horizontalCenter; top: band.bottom; topMargin: -4 }
                text: root.day.getDate()
                font.family: root.fontFamily
                font.pixelSize: 64
                color: root.showingToday ? root.inkColor : "#4a4a4a"
                style: Text.Raised
                styleColor: "#ffffff"
            }

            Text {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 9 }
                text: Qt.locale().standaloneMonthName(root.day.getMonth(), Locale.LongFormat) + " " + root.day.getFullYear()
                font.family: root.fontFamily
                font.pixelSize: 11
                color: root.labelColor
            }
        }
    }

    // black glass, as on the rest of the theme
    component GlassTile: Rectangle {
        border.color: "#000000"
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#6e6e6e" }
            GradientStop { position: 0.49; color: "#3c3c3c" }
            GradientStop { position: 0.5; color: "#1c1c1c" }
            GradientStop { position: 1.0; color: "#2e2e2e" }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: Math.max(0, parent.radius - 0.5)
            color: "transparent"
            border.color: "#40ffffff"
        }
    }

    // small triangle button
    component Arrow: Item {
        id: arrow
        property bool pointsLeft: true
        property bool light: false      // on the black bar
        signal clicked()
        width: 13
        height: 13

        Rectangle {
            anchors.fill: parent
            radius: 2
            visible: arrowMa.containsMouse
            color: arrow.light ? (arrowMa.pressed ? "#40ffffff" : "#26ffffff")
                               : (arrowMa.pressed ? "#26000000" : "#14000000")
            border.color: arrow.light ? "#50ffffff" : "#30000000"
        }

        Canvas {
            anchors.centerIn: parent
            width: 6
            height: 8
            property color fill: arrow.light ? (arrowMa.containsMouse ? "#ffffff" : "#c8c8c8")
                                             : (arrowMa.containsMouse ? "#000000" : "#5a5a5a")
            onFillChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = fill;
                ctx.beginPath();
                if (arrow.pointsLeft) {
                    ctx.moveTo(width, 0); ctx.lineTo(0, height / 2); ctx.lineTo(width, height);
                } else {
                    ctx.moveTo(0, 0); ctx.lineTo(width, height / 2); ctx.lineTo(0, height);
                }
                ctx.closePath();
                ctx.fill();
            }
        }

        MouseArea {
            id: arrowMa
            anchors.fill: parent
            hoverEnabled: true
            onClicked: arrow.clicked()
        }
    }
}
