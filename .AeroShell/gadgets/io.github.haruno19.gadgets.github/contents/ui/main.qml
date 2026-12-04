/*
 * GitHub gadget for the VistaThemePlasma Windows Sidebar: pull requests that
 * wait for your review, then your own open ones (at most 5), with a status
 * light for their checks (green passed, red failed, pulsing amber running,
 * gray none). Click one to open it in the browser. A status bar at the bottom
 * has the counts and a refresh button. Read-only.
 *
 * Data: ../code/prs.py (one `gh api graphql` query) every 5 minutes.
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
    readonly property int gadgetHeight: 12 + Math.max(1, items.length) * rowHeight + statusHeight

    Layout.minimumWidth: gadgetWidth
    Layout.maximumWidth: gadgetWidth
    Layout.minimumHeight: gadgetHeight
    Layout.maximumHeight: gadgetHeight
    onGadgetHeightChanged: requestSizeUpdate()

    Plasmoid.backgroundHints: "NoBackground"
    preferredRepresentation: fullRepresentation

    readonly property string fontFamily: "Segoe UI"

    readonly property string fetchCmd: "python3 -I '" + decodeURIComponent(Qt.resolvedUrl("../code/prs.py").toString().replace(/^file:\/\//, "")) + "'"

    // [{ kind, title, url, repo, number, draft, checks, decision, author }]
    property var items: []
    property int mine: 0
    property int review: 0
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
                root.items = r.items;
                root.mine = r.mine;
                root.review = r.review;
            } else {
                // keep the last list on a hiccup, say why if there's none
                root.error = r.error;
            }
        }
    }

    Timer {
        interval: 300000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // "repo #12 · review", the tag coloured
    function detail(pr: var): string {
        let tag = "";
        if (pr.kind === "review") tag = "<font color='#7cc4ff'>review</font>";
        else if (pr.draft) tag = "draft";
        else if (pr.decision === "APPROVED") tag = "<font color='#6fe06a'>approved</font>";
        else if (pr.decision === "CHANGES_REQUESTED") tag = "<font color='#ff8a70'>changes</font>";
        return pr.repo + " #" + pr.number + (tag ? " · " + tag : "");
    }
    function checksColor(state: var): color {
        if (state === "SUCCESS") return "#3fd23a";
        if (state === "FAILURE" || state === "ERROR") return "#e8503a";
        if (state === "PENDING" || state === "EXPECTED") return "#e2b42a";
        return "#5a5a5a";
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
                model: root.items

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

                    // checks light
                    Rectangle {
                        id: light
                        anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                        width: 9
                        height: 9
                        radius: 4.5
                        border.color: "#a0000000"
                        readonly property color base: root.checksColor(row.modelData.checks)
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.lighter(light.base, 1.6) }
                            GradientStop { position: 1.0; color: light.base }
                        }
                        SequentialAnimation on opacity {
                            running: row.modelData.checks === "PENDING" || row.modelData.checks === "EXPECTED"
                            loops: Animation.Infinite
                            onRunningChanged: if (!running) light.opacity = 1
                            NumberAnimation { to: 0.35; duration: 600 }
                            NumberAnimation { to: 1; duration: 600 }
                        }
                    }

                    Text {
                        id: title
                        anchors { left: light.right; leftMargin: 6; right: parent.right; rightMargin: 4; top: parent.top; topMargin: 2 }
                        text: row.modelData.title
                        elide: Text.ElideRight
                        font.family: root.fontFamily
                        font.pixelSize: 11
                        font.bold: !row.modelData.draft
                        color: row.modelData.draft ? "#d8ffffff" : "#ffffff"
                        style: Text.Raised
                        styleColor: "#80000000"
                    }
                    Text {
                        anchors { left: title.left; right: title.right; top: title.bottom; topMargin: -1 }
                        text: root.detail(row.modelData)
                        textFormat: Text.StyledText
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
                        onClicked: Qt.openUrlExternally(row.modelData.url)
                    }
                }
            }

            Text {
                visible: root.items.length === 0
                width: parent.width
                height: root.rowHeight
                leftPadding: 6
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: !root.loaded ? "Checking GitHub..."
                    : root.error !== "" ? root.error
                    : "No open pull requests"
                font.family: root.fontFamily
                font.pixelSize: 11
                color: "#b0ffffff"

                MouseArea {
                    anchors.fill: parent
                    enabled: root.loaded && root.error === ""
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: Qt.openUrlExternally("https://github.com/pulls")
                }
            }
        }

        // status bar: counts on the left, refresh on the right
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
                    : root.error !== "" && root.items.length > 0 ? "Offline"
                    : root.error !== "" ? ""
                    : root.review > 0 ? root.review + " to review · " + root.mine + " open"
                    : root.mine + " open"
                elide: Text.ElideRight
                font.family: root.fontFamily
                font.pixelSize: 10
                font.bold: root.review > 0 && root.error === ""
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
