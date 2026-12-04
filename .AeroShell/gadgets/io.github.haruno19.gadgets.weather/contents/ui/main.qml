/*
 * Weather gadget for the VistaThemePlasma Windows Sidebar, after Vista's own:
 * a tile whose sky follows the weather and the time of day (blue sun, grey
 * clouds, slate rain, pale snow, purple storms, navy nights), the Vista theme's
 * glossy weather icon, the temperature, the condition and the city, and the
 * next three days. Hover the top for feels-like, humidity and wind; click it
 * to fold the forecast away or back (remembered).
 *
 * The city is set from the gadget's right-click menu (Set City...).
 * Data: ../code/weather.py (Open-Meteo, no key) every 30 minutes.
 */
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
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
    readonly property int topHeight: 66
    readonly property int forecastHeight: 50
    readonly property bool showForecast: Plasmoid.configuration.showForecast
    readonly property bool forecastShown: showForecast && days.length > 0
    readonly property int gadgetHeight: 6 + topHeight + (forecastShown ? forecastHeight : 0)

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: "Set City..."
            icon.name: "mark-location"
            onTriggered: Plasmoid.internalAction("configure").trigger()
        },
        PlasmaCore.Action {
            text: "Refresh"
            icon.name: "view-refresh"
            onTriggered: root.refresh()
        }
    ]

    readonly property string fontFamily: "Segoe UI"
    readonly property string city: Plasmoid.configuration.city

    function shellQuote(s: string): string {
        return "'" + s.replace(/'/g, "'\\''") + "'";
    }
    readonly property string scriptPath: decodeURIComponent(Qt.resolvedUrl("../code/weather.py").toString().replace(/^file:\/\//, ""))

    // from weather.py
    property bool loaded: false
    property string error: ""
    property string place: ""
    property var now: null
    property var days: []           // the next three days (today left out)

    function refresh(): void {
        if (!city) {
            loaded = true;
            error = "No city";
            return;
        }
        executable.connectSource("python3 -I " + shellQuote(scriptPath) + " " + shellQuote(city));
    }
    onCityChanged: {
        now = null;
        days = [];
        loaded = false;
        refresh();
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
                root.place = r.place;
                root.now = r.now;
                root.days = r.days.slice(1, 4);
            } else {
                root.error = r.error;     // keep the last weather on a hiccup
            }
        }
    }

    Timer {
        interval: 1800000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // ---- WMO weather codes ------------------------------------------------
    // sky: "clear" | "partly" | "cloudy" | "rain" | "snow" | "storm"
    function sky(code: int): string {
        if (code === 0) return "clear";
        if (code <= 2) return "partly";
        if (code <= 48) return "cloudy";
        if (code >= 95) return "storm";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "snow";
        return "rain";
    }
    function conditionName(code: int): string {
        const names = {
            0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Overcast",
            45: "Fog", 48: "Freezing fog",
            51: "Light drizzle", 53: "Drizzle", 55: "Heavy drizzle",
            56: "Freezing drizzle", 57: "Freezing drizzle",
            61: "Light rain", 63: "Rain", 65: "Heavy rain",
            66: "Freezing rain", 67: "Freezing rain",
            71: "Light snow", 73: "Snow", 75: "Heavy snow", 77: "Snow grains",
            80: "Showers", 81: "Showers", 82: "Heavy showers",
            85: "Snow showers", 86: "Snow showers",
            95: "Thunderstorm", 96: "Thunderstorm", 99: "Thunderstorm"
        };
        return names[code] || "";
    }
    // the Vista icon theme's names
    function iconFor(code: int, day: bool): string {
        let name;
        if (code === 0) name = "weather-clear";
        else if (code <= 2) name = "weather-few-clouds";
        else if (code === 3) name = "weather-overcast";
        else if (code <= 48) name = "weather-fog";
        else if (code <= 55 || (code >= 80 && code <= 81)) name = "weather-showers-scattered";
        else if (code <= 57 || code === 66 || code === 67) name = "weather-snow-rain";
        else if (code <= 65 || code === 82) name = "weather-showers";
        else if (code <= 77 || code === 85 || code === 86) name = "weather-snow";
        else name = "weather-storm";
        if (!day && (name === "weather-clear" || name === "weather-few-clouds"))
            name += "-night";
        return name;
    }
    // [top, bottom] of the tile's sky
    function skyColors(code: int, day: bool): var {
        const s = sky(code);
        if (!day)
            return s === "clear" || s === "partly" ? ["#0b1a3d", "#2d4f8a"]
                 : s === "storm" ? ["#14121f", "#3a3452"]
                 : ["#1b2330", "#47566b"];
        return s === "clear"  ? ["#2a78d4", "#8fcaf5"]
             : s === "partly" ? ["#3f80c8", "#a9cdea"]
             : s === "cloudy" ? ["#66788c", "#b9c4cf"]
             : s === "rain"   ? ["#3b4c63", "#7f93ab"]
             : s === "snow"   ? ["#7890b0", "#e0e9f3"]
             :                  ["#2a2a46", "#625c80"];
    }
    function temp(t: var): string {
        return t === undefined || t === null ? "" : Math.round(t) + "°";
    }

    readonly property var colors: now ? skyColors(now.code, now.day) : ["#3f80c8", "#a9cdea"]

    fullRepresentation: Item {
        implicitWidth: root.gadgetWidth
        implicitHeight: root.gadgetHeight

        // the sky tile
        Rectangle {
            id: tile
            anchors.fill: parent
            anchors.margins: 3
            radius: 5
            border.color: "#c0000000"
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.colors[0]; Behavior on color { ColorAnimation { duration: 800 } } }
                GradientStop { position: 1.0; color: root.colors[1]; Behavior on color { ColorAnimation { duration: 800 } } }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#b0000000"
                shadowBlur: 0.35
                shadowVerticalOffset: 1
            }

            // gloss
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
                height: Math.min(30, parent.height / 2)
                radius: 4
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#55ffffff" }
                    GradientStop { position: 1.0; color: "#05ffffff" }
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 4
                color: "transparent"
                border.color: "#50ffffff"
            }
        }

        // ---- now
        Item {
            id: nowArea
            anchors { left: tile.left; right: tile.right; top: tile.top }
            height: root.topHeight

            HoverHandler { id: topHover }
            TapHandler {
                enabled: root.days.length > 0
                onTapped: Plasmoid.configuration.showForecast = !root.showForecast
            }
            HoverHandler {
                enabled: root.days.length > 0
                cursorShape: Qt.PointingHandCursor
            }

            // small white triangle: down when the forecast is open, right when folded
            Canvas {
                anchors { left: parent.left; leftMargin: 6; bottom: parent.bottom; bottomMargin: 3 }
                width: 7
                height: 7
                visible: root.days.length > 0
                opacity: topHover.hovered ? 1 : 0.55
                property bool open: root.showForecast
                onOpenChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.fillStyle = "#ffffff";
                    ctx.shadowColor = "rgba(0,0,0,0.5)";
                    ctx.shadowOffsetY = 1;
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

            Kirigami.Icon {
                id: bigIcon
                anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
                width: 48
                height: 48
                source: root.now ? root.iconFor(root.now.code, root.now.day) : "weather-none-available"
                visible: root.now !== null
            }

            Column {
                anchors { right: parent.right; rightMargin: 7; left: bigIcon.right; leftMargin: 2; verticalCenter: parent.verticalCenter }
                visible: root.now !== null

                ShadowText {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    text: root.now ? root.temp(root.now.temp) : ""
                    font.pixelSize: 26
                    font.bold: true
                }
                ShadowText {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideLeft
                    text: !root.now ? ""
                        : topHover.hovered ? "Feels " + root.temp(root.now.feels) + " · " + Math.round(root.now.wind) + " km/h"
                        : root.conditionName(root.now.code)
                    font.pixelSize: 9
                }
                ShadowText {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    text: topHover.hovered && root.now ? root.now.humidity + "% humidity"
                        : root.error === "Offline" ? root.place + " (offline)"
                        : root.place
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            // no weather yet
            ShadowText {
                anchors { fill: parent; margins: 8 }
                visible: root.now === null
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.WordWrap
                text: !root.loaded ? "Checking the weather..."
                    : root.error === "No city" ? "Right-click > Set City..."
                    : root.error === "City not found" ? "\"" + root.city + "\" not found"
                    : "Can't reach the weather service"
                font.pixelSize: 10
            }
        }

        // ---- the next three days
        Item {
            anchors { left: tile.left; right: tile.right; top: nowArea.bottom; leftMargin: 4; rightMargin: 4 }
            height: root.forecastHeight - 3
            visible: root.forecastShown

            // a frosted strip
            Rectangle {
                anchors.fill: parent
                radius: 4
                color: "#26000000"
                border.color: "#30ffffff"
            }

            Row {
                anchors.fill: parent
                Repeater {
                    model: root.days
                    Item {
                        required property var modelData
                        required property int index
                        width: parent.width / 3
                        height: parent.height

                        Rectangle {
                            visible: index > 0
                            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; topMargin: 6; bottomMargin: 6 }
                            width: 1
                            color: "#30ffffff"
                        }
                        ShadowText {
                            id: dayName
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 2 }
                            text: Qt.locale().dayName(new Date(modelData.date + "T12:00:00").getDay(), Locale.ShortFormat)
                            font.pixelSize: 9
                            font.bold: true
                        }
                        Kirigami.Icon {
                            id: dayIcon
                            anchors { horizontalCenter: parent.horizontalCenter; top: dayName.bottom }
                            width: 22
                            height: 22
                            source: root.iconFor(modelData.code, true)
                        }
                        Row {
                            anchors { horizontalCenter: parent.horizontalCenter; top: dayIcon.bottom; topMargin: -1 }
                            spacing: 3
                            ShadowText { text: root.temp(modelData.max); font.pixelSize: 9; font.bold: true }
                            ShadowText { text: root.temp(modelData.min); font.pixelSize: 9; color: "#c8ffffff" }
                        }
                    }
                }
            }
        }
    }

    // white text with a soft dark shadow, readable on any sky
    component ShadowText: Text {
        font.family: root.fontFamily
        color: "#ffffff"
        style: Text.Raised
        styleColor: "#90000000"
    }
}
