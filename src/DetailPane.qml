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
    property bool closable: false // slid out over the list, in a narrow window
    signal closed()
    // Very short: the graph and command give way to the buttons.
    readonly property bool tiny: closable && height < 470

    // A short window gets the tight layout too, or the buttons fall off it.
    readonly property bool compact: backend.compact || height < 600
    readonly property int small: compact ? 10 : 11
    readonly property bool has: info.id !== undefined
    readonly property bool actionable: has && info.self !== true

    color: theme.colors.dark_background || Qt.darker(theme.background, 1.2)

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: backend.pad
        visible: pane.has
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentHeight: all.height

    ColumnLayout {
        id: all
        width: flick.width
        height: Math.max(implicitHeight, flick.height)
        spacing: pane.compact ? 4 : 8

        RowLayout {
            spacing: pane.compact ? 8 : 12
            AppIcon { implicitWidth: pane.compact ? 26 : 40; implicitHeight: implicitWidth; icon: pane.info.icon || ""; name: pane.info.name || "" }
            ColumnLayout {
                spacing: pane.compact ? 0 : 2
                Label {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: pane.info.name || ""
                    font.pixelSize: pane.compact ? 13 : 18
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Value {
                    Layout.fillWidth: true
                    copy: pane.has ? String(pane.info.pid) : ""
                    text: pane.has ? "PID " + pane.info.pid + " · " + pane.info.user : ""
                    font.pixelSize: pane.small
                    opacity: 0.55
                    elide: Text.ElideRight
                }
            }
            ActionButton {
                objectName: "closeDetails"
                visible: pane.closable
                Layout.alignment: Qt.AlignTop
                implicitWidth: 26
                implicitHeight: 26
                centered: true
                text: "✕"
                tip: qsTr("Hide")
                onClicked: pane.closed()
            }
        }
        Label {
            Layout.fillWidth: true
            visible: !pane.tiny
            textFormat: Text.PlainText
            text: pane.info.command || ""
            font.pixelSize: pane.small
            opacity: 0.45
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        RowLayout {
            visible: !pane.tiny
            Layout.topMargin: pane.compact ? 2 : 6
            Label { text: qsTr("CPU, last 2 minutes"); font.pixelSize: pane.small; opacity: 0.55; Layout.fillWidth: true }
            Value {
                text: pane.has ? pane.format.percent(pane.info.history[pane.info.history.length - 1] || 0) : ""
                font.pixelSize: pane.small
                color: theme.accent
            }
        }
        // Follows the readings, so a quiet app still shows its shape.
        Plot {
            visible: !pane.tiny
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: pane.compact ? 44 : 64
            format: pane.format
            least: pane.compact ? 44 : 64
            values: pane.info.history || []
            ceiling: 0
            details: false
            color: theme.accent
        }
        // Cards, or compact, a plain table.
        GridLayout {
            Layout.topMargin: pane.compact ? 2 : 6
            columns: pane.compact ? 1 : 2
            rowSpacing: pane.compact ? 1 : 6
            columnSpacing: 6
            uniformCellWidths: true

            Repeater {
                model: pane.has ? [
                    { key: qsTr("Memory"), value: pane.format.bytes(pane.info.memory) },
                    { key: "VRAM", value: pane.info.vram > 0 ? pane.format.bytes(pane.info.vram) : "—" },
                    { key: qsTr("Running for"), value: pane.format.duration(pane.info.running) },
                    { key: qsTr("Threads"), value: String(pane.info.threads) }
                ] : []
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: pane.compact ? 17 : 50
                    radius: Math.min(5, theme.radius)
                    color: pane.compact ? "transparent" : Qt.alpha(theme.foreground, 0.045)

                    Column {
                        visible: !pane.compact
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Label { text: modelData.key; font.pixelSize: 10; opacity: 0.55 }
                        Value { text: modelData.value; font.pixelSize: 14 }
                    }
                    RowLayout {
                        visible: pane.compact
                        anchors.fill: parent
                        Label { Layout.fillWidth: true; text: modelData.key; opacity: 0.55 }
                        Value { text: modelData.value }
                    }
                }
            }
        }
        Label {
            text: qsTr("%Ln processes", "", pane.has ? pane.info.children.length : 0)
            font.pixelSize: pane.small
            opacity: 0.55
            Layout.topMargin: pane.compact ? 4 : 8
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
            ScrollBar.vertical: ThinScrollBar {}
            delegate: Item {
                id: child
                required property int index
                readonly property var process: pane.info.children[index] || ({})
                width: ListView.view.width
                height: pane.compact ? 17 : 24

                HoverHandler { id: hover }
                RowLayout {
                    anchors.fill: parent
                    anchors.rightMargin: 10
                    spacing: 8
                    Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: (child.process.name || "") + "  " + (child.process.pid || "")
                        font.pixelSize: pane.compact ? 11 : 12
                        elide: Text.ElideRight
                    }
                    Value { text: pane.format.percent(child.process.cpu || 0); font.pixelSize: pane.compact ? 11 : 12; opacity: 0.7 }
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
                : pane.has && !pane.info.own ? qsTr("Run by another user: you'll be asked for your password.") : ""
            color: backend.error !== "" ? (theme.colors.red || theme.accent) : theme.foreground
            opacity: backend.error !== "" ? 1 : 0.6
            font.pixelSize: pane.small
            wrapMode: Text.Wrap
        }
        RowLayout {
            spacing: 4
            Label { Layout.fillWidth: true; text: qsTr("Priority"); font.pixelSize: pane.small; opacity: 0.55 }
            Repeater {
                model: [
                    { level: "low", label: qsTr("Low") },
                    { level: "normal", label: qsTr("Normal") },
                    { level: "high", label: qsTr("High") }
                ]
                ActionButton {
                    required property var modelData
                    objectName: "priority-" + modelData.level
                    implicitHeight: pane.compact ? 22 : 28
                    small: pane.compact
                    enabled: pane.actionable
                    text: modelData.label
                    checked: pane.has && pane.info.priority === modelData.level
                    onClicked: if (!checked) backend.setPriority(backend.target(0), modelData.level)
                }
            }
        }
        ActionButton {
            Layout.fillWidth: true
            implicitHeight: pane.compact ? 26 : 34
            enabled: pane.actionable
            text: pane.has && pane.info.suspended ? qsTr("Resume") : qsTr("Suspend")
            keys: "S"
            onClicked: pane.act(pane.info.suspended ? "resume" : "suspend", 0)
        }
        ActionButton {
            Layout.fillWidth: true
            implicitHeight: pane.compact ? 26 : 34
            enabled: pane.actionable
            text: qsTr("End (ask to quit)")
            keys: "Del"
            onClicked: pane.act("end", 0)
        }
        ActionButton {
            Layout.fillWidth: true
            implicitHeight: pane.compact ? 26 : 34
            enabled: pane.actionable
            danger: true
            text: qsTr("Force kill")
            keys: "⇧ Del"
            onClicked: pane.act("kill", 0)
        }
    }

    }

    Label {
        anchors.centerIn: parent
        visible: !pane.has
        text: qsTr("Nothing selected")
        opacity: 0.5
    }
}
