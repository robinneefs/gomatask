import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The services behind the desktop, with start, stop and restart.
Item {
    id: view
    required property var format
    property string scope: "all" // "all", "user", "system" or "failed"
    property string filter: ""
    signal ask(string title, string detail, var accept)

    readonly property var shown: {
        const needle = filter.trim().toLowerCase()
        return units.services.filter(s => (scope === "all" || (scope === "failed" ? s.active === "failed" : s.scope === scope))
            && (needle === "" || s.name.toLowerCase().indexOf(needle) >= 0 || s.detail.toLowerCase().indexOf(needle) >= 0))
    }
    readonly property int failed: units.services.filter(s => s.active === "failed").length

    onVisibleChanged: if (visible) units.refreshServices()
    Component.onCompleted: if (visible) units.refreshServices()
    Timer { interval: 5000; repeat: true; running: view.visible && !backend.hidden; onTriggered: units.refreshServices() }

    function act(service, action) {
        const go = () => units.act(service.scope, service.unit, action)
        if (action !== "start" && service.critical)
            view.ask((action === "stop" ? qsTr("Stop %1?") : qsTr("Restart %1?")).arg(service.name),
                     qsTr("Your desktop uses this. You could lose sound, network or your whole session."), go)
        else if (action === "stop")
            view.ask(qsTr("Stop %1?").arg(service.name), qsTr("Whatever relies on it stops working until it is started again."), go)
        else
            go()
    }

    RowLayout {
        id: bar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: backend.pad
        spacing: 8

        Row {
            spacing: 2
            Repeater {
                model: [
                    { key: "all", label: qsTr("All") },
                    { key: "user", label: qsTr("Yours") },
                    { key: "system", label: qsTr("System") },
                    { key: "failed", label: view.failed > 0 ? qsTr("Failed (%1)").arg(view.failed) : qsTr("Failed") }
                ]
                ActionButton {
                    required property var modelData
                    implicitHeight: 26
                    text: modelData.label
                    checked: view.scope === modelData.key
                    onClicked: view.scope = modelData.key
                }
            }
        }
        Label {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: units.error
            color: theme.colors.red || theme.accent
            elide: Text.ElideRight
        }
    }

    Label {
        anchors.centerIn: parent
        visible: view.shown.length === 0
        text: units.services.length === 0 ? qsTr("Reading…") : qsTr("Nothing matches")
        opacity: 0.5
    }

    ListView {
        id: list
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: bar.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: backend.pad
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: view.shown.length
        ScrollBar.vertical: ThinScrollBar {}
        delegate: Item {
            id: row
            required property int index
            readonly property var service: view.shown[index] || ({})
            readonly property bool running: service.active === "active" || service.active === "activating"
            width: ListView.view.width
            height: backend.compact ? 28 : 38

            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(theme.foreground, over.hovered ? 0.06 : row.index % 2 ? 0.025 : 0)
            }
            HoverHandler { id: over }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: backend.pad
                anchors.rightMargin: backend.pad
                spacing: 10

                Rectangle {
                    implicitWidth: 7
                    implicitHeight: 7
                    radius: 4
                    color: row.service.active === "failed" ? (theme.colors.red || theme.accent)
                         : row.service.state === "running" ? (theme.colors.green || theme.accent)
                         : Qt.alpha(theme.foreground, 0.25)
                }
                Label {
                    Layout.fillWidth: view.width < 760
                    Layout.preferredWidth: view.width < 760 ? 1 : Math.min(280, view.width * 0.3)
                    textFormat: Text.PlainText
                    text: row.service.name || ""
                    elide: Text.ElideRight
                }
                Label {
                    visible: view.width >= 760
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: row.service.detail || ""
                    opacity: 0.5
                    elide: Text.ElideRight
                }
                Label { visible: view.width >= 640; Layout.preferredWidth: 60; text: row.service.scope === "user" ? qsTr("yours") : qsTr("system"); opacity: 0.5 }
                Label { visible: view.width >= 540; Layout.preferredWidth: 60; textFormat: Text.PlainText; text: row.service.state || ""; opacity: 0.7 }
                Label {
                    visible: view.width >= 460
                    Layout.preferredWidth: 66
                    horizontalAlignment: Text.AlignRight
                    text: row.service.memory > 0 ? view.format.bytes(row.service.memory) : "·"
                    opacity: row.service.memory > 0 ? 1 : 0.3
                }
                Row {
                    // Narrow, the buttons are their symbols.
                    readonly property bool symbols: view.width < 540
                    Layout.preferredWidth: symbols ? 60 : backend.compact ? 132 : 148
                    layoutDirection: Qt.RightToLeft
                    spacing: 4
                    ActionButton {
                        implicitHeight: row.height - 6
                        readonly property string word: row.running ? qsTr("Stop") : qsTr("Start")
                        text: parent.symbols ? (row.running ? "\uf04d" : "\uf04b") : word
                        tip: parent.symbols ? word : ""
                        implicitWidth: parent.symbols ? 28 : implicitContent
                        centered: parent.symbols
                        onClicked: view.act(row.service, row.running ? "stop" : "start")
                    }
                    ActionButton {
                        visible: row.running
                        implicitHeight: row.height - 6
                        text: parent.symbols ? "\uf01e" : qsTr("Restart")
                        tip: parent.symbols ? qsTr("Restart") : ""
                        implicitWidth: parent.symbols ? 28 : implicitContent
                        centered: parent.symbols
                        onClicked: view.act(row.service, "restart")
                    }
                }
            }
        }
    }
}
