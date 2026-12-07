import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Start a program, for when the launcher or the desktop can't.
Dialog {
    id: dialog
    property bool terminal: false
    property string problem

    modal: true
    focus: true
    padding: 24
    topPadding: 24
    bottomPadding: 24
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.25 : 0.55) }
    background: Rectangle {
        color: theme.background
        border.color: theme.colors.selection || Qt.alpha(theme.foreground, 0.2)
        radius: theme.radius
    }

    function go() {
        problem = backend.run(command.text, terminal)
        if (problem === "") close()
    }

    contentItem: ColumnLayout {
        spacing: 12
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Label { text: qsTr("Run a command"); font.pixelSize: 17 }
        Field {
            id: command
            objectName: "runCommand"
            Layout.fillWidth: true
            placeholder: qsTr("A program, with anything it takes")
            onAccepted: dialog.go()
            onEdited: dialog.problem = ""
        }
        RowLayout {
            spacing: 12
            Label { Layout.fillWidth: true; text: qsTr("In a terminal") }
            ToggleMark {
                checked: dialog.terminal
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dialog.terminal = !dialog.terminal }
            }
        }
        Label {
            Layout.fillWidth: true
            visible: text !== ""
            textFormat: Text.PlainText
            text: dialog.problem
            wrapMode: Text.Wrap
            color: theme.colors.red || theme.accent
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 8
            ActionButton { text: qsTr("Cancel"); keys: "Esc"; onClicked: dialog.close() }
            ActionButton { text: qsTr("Run"); keys: "Enter"; checked: true; enabled: command.text.trim() !== ""; onClicked: dialog.go() }
        }
    }
    onOpened: { problem = ""; command.take() }
}
