import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: tile
    property string title
    property string value
    property string detail
    property color tint
    property alias values: graph.values
    property alias maximum: graph.maximum

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 104
    radius: theme.radius
    color: theme.colors.dark_background || Qt.darker(theme.background, 1.2)

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 8
        spacing: 2

        RowLayout {
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Label { text: tile.title; font.pixelSize: 11; opacity: 0.6; Layout.fillWidth: true; elide: Text.ElideRight }
            Label { text: tile.value; font.pixelSize: 22; color: tile.tint }
        }
        Label {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            text: tile.detail
            font.pixelSize: 11
            opacity: 0.6
            elide: Text.ElideRight
        }
        Graph {
            id: graph
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: tile.tint
        }
    }
}
