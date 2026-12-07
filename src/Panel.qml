import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A card in a hardware view: a title, an optional note, then its content.
Rectangle {
    id: panel
    property string title
    property string note
    property color tint: theme.accent
    default property alias content: body.data

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + (backend.compact ? 34 : 44)
    radius: Math.min(5, theme.radius)
    color: theme.colors.dark_background || Qt.darker(theme.background, 1.2)
    border.color: Qt.alpha(theme.foreground, 0.07)

    RowLayout {
        id: head
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: backend.compact ? 8 : 12
        spacing: 8
        Rectangle { implicitWidth: 7; implicitHeight: 7; radius: 4; color: panel.tint }
        Label {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: panel.title
            font.pixelSize: 11
            font.letterSpacing: 1
            opacity: 0.7
            elide: Text.ElideRight
        }
        Label { textFormat: Text.PlainText; text: panel.note; font.pixelSize: 11; opacity: 0.55 }
    }
    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: head.bottom
        anchors.margins: backend.compact ? 8 : 12
        anchors.topMargin: 8
        spacing: 6
    }
}
