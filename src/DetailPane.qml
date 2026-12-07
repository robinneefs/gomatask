import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Everything about the selected app, and what can be done to it.
Rectangle {
    id: pane
    required property var format
    property var info: backend.selected
    // action, and the pid of one process in the app, or 0 for all of it.
    signal act(string action, int pid)

    readonly property bool has: info.id !== undefined
    readonly property bool actionable: has && info.own === true && info.self !== true

    color: theme.colors.dark_background || Qt.darker(theme.background, 1.2)

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 8
        visible: pane.has

        RowLayout {
            spacing: 10
            AppIcon { implicitWidth: 28; implicitHeight: 28; icon: pane.info.icon || ""; name: pane.info.name || "" }
            Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: pane.info.name || ""
                font.pixelSize: 17
                elide: Text.ElideRight
            }
        }
        Label {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: pane.info.command || ""
            font.pixelSize: 11
            opacity: 0.6
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        Label { text: qsTr("CPU, last 5 minutes"); font.pixelSize: 11; opacity: 0.6; Layout.topMargin: 4 }
        Graph {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            values: pane.info.history || []
            // A quiet app still shows its shape.
            maximum: Math.max(5, Math.max(0, ...(pane.info.history || [])) * 1.2)
            color: theme.accent
        }
        Repeater {
            model: pane.has ? [
                { key: "PID", value: String(pane.info.pid) },
                { key: qsTr("User"), value: pane.info.user },
                { key: qsTr("Running for"), value: pane.format.duration(pane.info.running) },
                { key: qsTr("Threads"), value: String(pane.info.threads) },
                { key: qsTr("Memory"), value: pane.format.bytes(pane.info.memory) },
                { key: "VRAM", value: pane.info.vram > 0 ? pane.format.bytes(pane.info.vram) : "—" }
            ] : []
            delegate: RowLayout {
                required property var modelData
                Label { text: modelData.key; opacity: 0.6; Layout.fillWidth: true }
                Label { textFormat: Text.PlainText; text: modelData.value }
            }
        }
        Label {
            text: qsTr("%Ln processes", "", pane.has ? pane.info.children.length : 0)
            font.pixelSize: 11
            opacity: 0.6
            Layout.topMargin: 4
        }
        ListView {
            id: members
            objectName: "children"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 40
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            // A count, not the list, so a refresh doesn't scroll back to the top.
            model: pane.has ? pane.info.children.length : 0
            ScrollBar.vertical: ScrollBar { policy: members.contentHeight > members.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
            delegate: Item {
                id: child
                required property int index
                readonly property var process: pane.info.children[index] || ({})
                width: ListView.view.width
                height: 24

                HoverHandler { id: hover }
                RowLayout {
                    anchors.fill: parent
                    anchors.rightMargin: 10
                    spacing: 8
                    Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: (child.process.name || "") + "  " + (child.process.pid || "")
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Label { text: pane.format.percent(child.process.cpu || 0); font.pixelSize: 12; opacity: 0.7 }
                    Label {
                        text: "✕"
                        opacity: pane.actionable && pane.info.children.length > 1 && hover.hovered ? 1 : 0
                        color: theme.colors.red || theme.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -5
                            enabled: parent.opacity > 0
                            onClicked: pane.act("end", child.process.pid)
                        }
                    }
                }
            }
        }
        Label {
            Layout.fillWidth: true
            visible: text !== ""
            textFormat: Text.PlainText
            text: backend.error !== "" ? backend.error
                : pane.has && pane.info.self ? qsTr("This is GomaTask itself.")
                : pane.has && !pane.info.own ? qsTr("Run by another user, so it can't be ended from here.") : ""
            color: backend.error !== "" ? (theme.colors.red || theme.accent) : theme.foreground
            opacity: backend.error !== "" ? 1 : 0.6
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }
        ActionButton {
            Layout.fillWidth: true
            enabled: pane.actionable
            text: pane.has && pane.info.suspended ? qsTr("Resume") : qsTr("Suspend")
            keys: "S"
            onClicked: pane.act(pane.info.suspended ? "resume" : "suspend", 0)
        }
        ActionButton {
            Layout.fillWidth: true
            enabled: pane.actionable
            text: qsTr("End (ask to quit)")
            keys: "Del"
            onClicked: pane.act("end", 0)
        }
        ActionButton {
            Layout.fillWidth: true
            enabled: pane.actionable
            danger: true
            text: qsTr("Force kill")
            keys: "⇧ Del"
            onClicked: pane.act("kill", 0)
        }
    }

    Label {
        anchors.centerIn: parent
        visible: !pane.has
        text: qsTr("Nothing selected")
        opacity: 0.5
    }
}
