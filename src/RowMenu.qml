import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// What can be done with one app, for a right click on its row. It holds on to
// the app it was opened for: the list can change underneath.
Menu {
    id: root
    property var target: ({})
    property var info: ({})
    readonly property bool actionable: info.self !== true
    readonly property color red: theme.colors.red || "#f38ba8"
    signal act(string action, var target)

    function openFor() {
        info = backend.selected
        target = backend.target(0)
        return info.id !== undefined && target.count !== undefined
    }

    implicitWidth: 240
    padding: 5
    modal: false
    focus: true
    enter: null
    exit: null
    background: Rectangle {
        color: theme.colors.dark_background || theme.background
        border.color: theme.colors.selection || Qt.alpha(theme.foreground, 0.2)
        radius: theme.radius
    }

    component Entry: MenuItem {
        id: entry
        property string keys
        property bool danger: false
        readonly property color ink: danger ? root.red : theme.foreground

        implicitWidth: root.availableWidth
        implicitHeight: backend.compact ? 24 : 30
        padding: 0
        indicator: null
        arrow: null
        background: Rectangle {
            radius: Math.min(4, theme.radius)
            color: entry.highlighted ? Qt.alpha(entry.danger ? root.red : theme.accent, 0.18) : "transparent"
        }
        contentItem: Item {
            opacity: entry.enabled ? 1 : 0.35
            Label {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: entry.text
                color: entry.ink
            }
            Label {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: entry.keys
                color: entry.ink
                opacity: 0.5
                font.pixelSize: 11
            }
        }
    }

    component Divider: MenuSeparator {
        padding: 4
        contentItem: Rectangle { implicitHeight: 1; color: Qt.alpha(theme.foreground, 0.1) }
    }

    // Says which app this is about.
    MenuItem {
        enabled: false
        implicitWidth: root.availableWidth
        implicitHeight: 30
        padding: 0
        indicator: null
        background: null
        contentItem: Label {
            leftPadding: 10
            rightPadding: 10
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
            text: root.info.name || ""
            font.bold: true
            elide: Text.ElideRight
        }
    }
    Divider {}
    Entry {
        objectName: "menuSuspend"
        enabled: root.actionable
        text: root.info.suspended ? qsTr("Resume") : qsTr("Suspend")
        keys: "S"
        onTriggered: root.act(root.info.suspended ? "resume" : "suspend", root.target)
    }
    Entry {
        objectName: "menuEnd"
        enabled: root.actionable
        text: qsTr("End (ask to quit)")
        keys: "Del"
        onTriggered: root.act("end", root.target)
    }
    Entry {
        enabled: root.actionable
        danger: true
        text: qsTr("Force kill")
        keys: "⇧ Del"
        onTriggered: root.act("kill", root.target)
    }
    Divider {}
    Entry {
        objectName: "menuLowPriority"
        enabled: root.actionable
        text: qsTr("Low priority")
        keys: root.info.priority === "low" ? "✓" : ""
        onTriggered: backend.setPriority(root.target, "low")
    }
    Entry {
        enabled: root.actionable
        text: qsTr("Normal priority")
        keys: root.info.priority === "normal" ? "✓" : ""
        onTriggered: backend.setPriority(root.target, "normal")
    }
    Entry {
        enabled: root.actionable
        text: qsTr("High priority")
        keys: root.info.priority === "high" ? "✓" : ""
        onTriggered: backend.setPriority(root.target, "high")
    }
    Divider {}
    Entry {
        enabled: (root.info.location || "") !== ""
        text: qsTr("Open file location")
        onTriggered: backend.openLocation(root.info.location)
    }
    Entry {
        text: qsTr("Copy PID")
        onTriggered: clipboard.put(String(root.info.pid))
    }
    Entry {
        enabled: (root.info.command || "") !== ""
        text: qsTr("Copy command")
        onTriggered: clipboard.put(root.info.command)
    }

    // QML reaches the clipboard only through a text field.
    property TextEdit clipboard: TextEdit {
        visible: false
        textFormat: TextEdit.PlainText
        function put(value) {
            text = value
            selectAll()
            copy()
            text = ""
        }
    }
}
