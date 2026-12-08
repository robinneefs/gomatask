import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// What starts when you log in, what it costs, and a switch for each.
Item {
    id: view
    required property var format
    readonly property var entries: units.startup
    // Disabling a part of the desktop is asked about first.
    signal ask(string title, string detail, var accept)

    onVisibleChanged: if (visible) units.refreshStartup()
    Component.onCompleted: if (visible) units.refreshStartup()

    function toggle(entry) {
        if (!entry.changeable) return
        const next = !entry.enabled
        if (!next && entry.critical)
            view.ask(qsTr("Stop starting %1?").arg(entry.name),
                     qsTr("Your desktop uses this. Something may stop working after you next log in."),
                     () => units.setStartup(entry.id, false))
        else
            units.setStartup(entry.id, next)
    }
    function cost(entry) {
        // A service knows its own memory; an app is looked up in the list.
        const bytes = entry.kind === "service" ? entry.memory : backend.memoryOf(entry.program || "")
        return bytes > 0 ? view.format.bytes(bytes) : ""
    }

    Label {
        anchors.centerIn: parent
        visible: view.entries.length === 0
        text: qsTr("Reading…")
        opacity: 0.5
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // A count, so a refresh doesn't scroll back to the top.
        model: view.entries.length
        ScrollBar.vertical: ThinScrollBar {}
        header: Label {
            width: list.width
            leftPadding: backend.pad
            rightPadding: backend.pad
            topPadding: backend.pad
            bottomPadding: backend.pad
            wrapMode: Text.Wrap
            font.pixelSize: 11
            opacity: 0.55
            text: units.error !== "" ? units.error : qsTr("Changes take effect the next time you log in. Omarchy's own start-up lines aren't listed.")
        }
        delegate: Item {
            id: row
            required property int index
            readonly property var entry: view.entries[index] || ({})
            width: ListView.view.width
            height: backend.compact ? 34 : 48

            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(theme.foreground, over.hovered ? 0.06 : row.index % 2 ? 0.025 : 0)
            }
            HoverHandler { id: over }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: backend.pad
                anchors.rightMargin: backend.pad
                spacing: 12

                Item {
                    implicitWidth: 40
                    implicitHeight: 22
                    ToggleMark {
                        anchors.centerIn: parent
                        visible: row.entry.changeable === true
                        checked: row.entry.enabled === true
                        scale: backend.compact ? 0.85 : 1
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: row.entry.changeable === true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.toggle(row.entry)
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    opacity: row.entry.enabled ? 1 : 0.5
                    Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: row.entry.name || ""; elide: Text.ElideRight }
                    Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: row.entry.detail || ""
                        font.pixelSize: 10
                        opacity: 0.55
                        elide: Text.ElideRight
                    }
                }
                Label {
                    visible: view.width >= 520
                    Layout.preferredWidth: 90
                    text: row.entry.kind === "app" ? qsTr("App") : row.entry.kind === "service" ? qsTr("Service") : qsTr("Hyprland")
                    font.pixelSize: 11
                    opacity: 0.55
                }
                Label {
                    Layout.preferredWidth: view.width >= 520 ? 80 : 64
                    horizontalAlignment: Text.AlignRight
                    text: view.cost(row.entry)
                }
            }
        }
    }
}
