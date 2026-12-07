import QtQuick
import QtQuick.Controls

// A flat button with its key shown at the far end.
Rectangle {
    id: button
    property string text
    property string keys
    property bool danger: false
    signal clicked()

    readonly property color ink: danger ? (theme.colors.darker_background || theme.background) : theme.foreground

    implicitHeight: 34
    implicitWidth: label.implicitWidth + hint.implicitWidth + (keys ? 40 : 28)
    radius: Math.min(4, theme.radius)
    opacity: enabled ? 1 : 0.4
    color: danger ? (theme.colors.red || "#f38ba8") : (theme.colors.lighter_background || theme.colors.selection || "#333333")

    Label {
        id: label
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: button.text
        color: button.ink
        font.bold: button.danger
    }
    Label {
        id: hint
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: button.keys
        color: button.ink
        opacity: 0.6
    }
    Rectangle {
        anchors.fill: parent
        radius: button.radius
        color: theme.foreground
        opacity: area.pressed ? 0.2 : area.containsMouse ? 0.1 : 0
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: button.clicked()
    }
}
