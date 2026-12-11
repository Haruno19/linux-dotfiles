/*
 * Local Models gadget for the VistaThemePlasma Windows Sidebar: the models of
 * the `llm` manager (~/dotfiles/llm), which one is loaded and whether it's
 * ready, loading or generating. Hover a model for its button: ▶ loads it
 * (`llm serve`, unloading the current one; right-click it to serve on the LAN,
 * `llm serve <id> network`), ■ unloads it (`llm stop`).
 *
 * Each row: the model's name, then its state, size and engine (llama.cpp or
 * strata), so two builds of one model can be told apart.
 *
 * Data: `llm list --gadget` for the models (the ones enabled in ~/dotfiles/llm/gadget.conf,
 * re-read every 5 minutes), ../code/status.sh every few seconds.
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
    readonly property int gadgetHeight: 12 + Math.max(1, models.length) * rowHeight

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    readonly property string statusCmd: "bash '" + decodeURIComponent(Qt.resolvedUrl("../code/status.sh").toString().replace(/^file:\/\//, "")) + "'"
    readonly property string listCmd: "llm list --gadget"

    // [{ id, name, size, engine }]
    property var models: []
    // from status.sh
    property string unitState: "inactive"
    property string currentModel: ""
    property bool network: false
    property int health: 0
    property bool busy: false
    // a model we just asked to load or unload, until the status catches up
    property string pending: ""

    readonly property bool loaded: unitState === "active" || unitState === "activating"

    // "ready" | "loading" | "busy" | "off" for one model
    function stateOf(id: string): string {
        if (!loaded || id !== currentModel)
            return "off";
        if (health === 200)
            return busy ? "busy" : "ready";
        return "loading";
    }

    function run(cmd: string): void {
        executable.connectSource(cmd);
    }
    function serve(id: string, lan: bool): void {
        pending = id;
        // detached: `llm serve` waits until the model is ready
        run("setsid -f llm serve '" + id + "'" + (lan ? " network" : "") + " >/dev/null 2>&1");
        pendingTimer.restart();
    }
    function stop(): void {
        pending = currentModel;
        run("llm stop");
        pendingTimer.restart();
    }

    function parseList(stdout: string): void {
        const out = [];
        // `llm list` columns: MODEL  SIZE  ENGINE  CTX def/max  DESCRIPTION
        for (const line of stdout.split("\n").slice(1)) {
            const cols = line.slice(2).trim().split(/\s{2,}/);
            if (cols.length < 5)
                continue;
            // "Qwen3.5 9B dense, UD-Q4_K_XL, ..." -> "Qwen3.5 9B dense"
            const name = cols.slice(4).join("  ").split(/,| \(/)[0].trim();
            out.push({ id: cols[0], name: name || cols[0], size: cols[1], engine: cols[2] });
        }
        models = out;
    }

    function parseStatus(stdout: string): void {
        const kv = {};
        for (const line of stdout.split("\n")) {
            const i = line.indexOf("=");
            if (i > 0)
                kv[line.slice(0, i)] = line.slice(i + 1);
        }
        unitState = kv.state || "inactive";
        currentModel = kv.model || "";
        network = kv.network === "1";
        health = parseInt(kv.health || "0");
        busy = kv.busy === "1";
    }

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            if (source === root.statusCmd)
                root.parseStatus(data["stdout"]);
            else if (source === root.listCmd && data["exit code"] === 0)
                root.parseList(data["stdout"]);
            else
                root.run(root.statusCmd);   // after serve / stop
            disconnectSource(source);
        }
    }

    Timer {
        interval: root.loaded ? 2000 : 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.statusCmd)
    }
    Timer {
        interval: 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.run(root.listCmd)
    }
    Timer {
        id: pendingTimer
        interval: 6000
        onTriggered: root.pending = ""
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
                model: root.models

                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property string st: root.stateOf(modelData.id)
                    readonly property bool waiting: root.pending === modelData.id
                    width: parent.width
                    height: root.rowHeight

                    HoverHandler { id: hover }

                    Rectangle {
                        visible: row.index > 0
                        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 6; rightMargin: 6 }
                        height: 1
                        color: "#30ffffff"
                    }

                    // status light
                    Rectangle {
                        id: light
                        anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                        width: 9
                        height: 9
                        radius: 4.5
                        border.color: "#a0000000"
                        readonly property color base: row.st === "ready" ? "#3fd23a"
                                                    : row.st === "busy" ? "#3fa0ff"
                                                    : row.st === "loading" ? "#e2b42a" : "#5a5a5a"
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.lighter(light.base, 1.6) }
                            GradientStop { position: 1.0; color: light.base }
                        }
                        SequentialAnimation on opacity {
                            running: row.st === "loading" || row.st === "busy" || row.waiting
                            loops: Animation.Infinite
                            onRunningChanged: if (!running) light.opacity = 1
                            NumberAnimation { to: 0.35; duration: 600 }
                            NumberAnimation { to: 1; duration: 600 }
                        }
                    }

                    Text {
                        id: label
                        anchors { left: light.right; leftMargin: 6; right: button.visible ? button.left : parent.right; rightMargin: 3; top: parent.top; topMargin: 2 }
                        text: row.modelData.name
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.bold: row.st !== "off"
                        color: row.st === "off" ? "#d8ffffff" : "#ffffff"
                        style: Text.Raised
                        styleColor: "#80000000"
                    }
                    Text {
                        anchors { left: label.left; right: label.right; top: label.bottom; topMargin: -1 }
                        text: row.waiting && row.st === "off" && root.currentModel !== row.modelData.id ? "Starting..."
                            : row.st === "ready" ? (root.network ? "Ready · LAN · " : "Ready · ") + row.modelData.engine
                            : row.st === "busy" ? "Generating..."
                            : row.st === "loading" ? "Loading..."
                            : "Off · " + row.modelData.size + " · " + row.modelData.engine
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 9
                        color: "#b0ffffff"
                    }

                    GlassButton {
                        id: button
                        anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
                        visible: hover.hovered
                        stopButton: row.st !== "off"
                        onClicked: stopButton ? root.stop() : root.serve(row.modelData.id, false)
                        onRightClicked: root.serve(row.modelData.id, true)
                    }
                }
            }

            Text {
                visible: root.models.length === 0
                width: parent.width
                height: root.rowHeight
                leftPadding: 6
                verticalAlignment: Text.AlignVCenter
                text: "No models (llm list)"
                font.family: root.fontFamily
                font.pixelSize: 11
                color: "#b0ffffff"
            }
        }
    }

    // small square glass button with ▶ or ■
    component GlassButton: Rectangle {
        id: btn
        property bool stopButton: false
        signal clicked()
        signal rightClicked()     // ▶ only: serve on the LAN
        width: 17
        height: 17
        radius: 3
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
        Canvas {
            anchors.centerIn: parent
            width: 7
            height: 8
            property bool square: btn.stopButton
            onSquareChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = "#ffffff";
                if (square) {
                    ctx.fillRect(0.5, 1, 7, 7);
                } else {
                    ctx.beginPath();
                    ctx.moveTo(0, 0); ctx.lineTo(width, height / 2); ctx.lineTo(0, height);
                    ctx.closePath();
                    ctx.fill();
                }
            }
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            // taking the right button here keeps the gadget's own menu from opening
            acceptedButtons: btn.stopButton ? Qt.LeftButton : (Qt.LeftButton | Qt.RightButton)
            onClicked: mouse => mouse.button === Qt.RightButton ? btn.rightClicked() : btn.clicked()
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
