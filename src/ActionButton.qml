import QtQuick
import QtQuick.Controls

// A quiet button with its key at the far end. A dangerous one is only tinted
// until the pointer is on it, or solid where it is the answer to a question.
Rectangle {
    id: button
    property string text
    property string keys
    property bool danger: false
    property bool solid: false
    property bool checked: false
    property bool centered: false // for a button that is only a symbol
    property bool small: false
    property string tip // names a button that is only a symbol
    signal clicked()

    readonly property color red: theme.colors.red || "#f38ba8"
    readonly property bool filled: danger && (solid || area.containsMouse)
    readonly property color ink: filled ? (theme.colors.darker_background || theme.background)
                                 : danger ? red : checked ? theme.accent : theme.foreground

    implicitHeight: 34
    readonly property real implicitContent: label.implicitWidth + (keys ? hint.width + 40 : 28)
    implicitWidth: implicitContent
    radius: Math.min(5, theme.radius)
    opacity: enabled ? 1 : 0.35
    color: filled ? red
         : danger ? Qt.alpha(red, 0.1)
         : checked ? Qt.alpha(theme.accent, 0.16)
         : Qt.alpha(theme.foreground, area.pressed ? 0.14 : area.containsMouse ? 0.11 : 0.06)
    border.color: danger ? Qt.alpha(red, 0.35) : checked ? Qt.alpha(theme.accent, 0.4) : "transparent"
    Behavior on color { ColorAnimation { duration: 120 } }

    Label {
        id: label
        x: button.centered ? (button.width - width) / 2
           : button.LayoutMirroring.enabled ? button.width - width - 14 : 14
        anchors.verticalCenter: parent.verticalCenter
        text: button.text
        color: button.ink
        font.bold: button.danger
        font.pixelSize: button.small ? 10 : backend.compact ? 11 : 13
    }
    Rectangle {
        id: hint
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        visible: button.keys !== ""
        width: key.implicitWidth + 12
        height: Math.min(20, button.height - 8)
        radius: Math.min(4, theme.radius)
        color: "transparent"
        border.color: Qt.alpha(button.ink, 0.22)

        Label {
            id: key
            anchors.centerIn: parent
            text: button.keys
            color: button.ink
            opacity: 0.6
            font.pixelSize: 11
        }
    }
    ToolTip.visible: tip !== "" && area.containsMouse
    ToolTip.delay: 400
    ToolTip.text: tip
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
