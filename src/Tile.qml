import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One part of the machine. A tile with a sortKey orders the list when clicked.
// Compact, it is a short strip with the graph beside the number.
Rectangle {
    id: tile
    property string title
    property string value
    property string unit
    property string detail
    property string sortKey
    property color tint
    property var values: []
    property real maximum: 100
    readonly property bool compact: backend.compact
    readonly property bool active: sortKey !== "" && backend.sortKey === sortKey
    readonly property int edge: compact ? 8 : 13

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: compact ? 50 : 124
    radius: theme.radius
    color: theme.colors.dark_background || Qt.darker(theme.background, 1.2)
    border.color: active ? Qt.alpha(tint, 0.55) : Qt.alpha(theme.foreground, hover.hovered && sortKey ? 0.18 : 0.07)

    HoverHandler { id: hover; cursorShape: tile.sortKey ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: tile.sortKey !== ""; onTapped: if (!tile.active) backend.sortBy(tile.sortKey) }

    Graph {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        width: tile.compact ? parent.width * 0.42 : parent.width - 2
        height: tile.compact ? parent.height - 8 : parent.height - 86
        values: tile.values
        maximum: tile.maximum
        color: tile.tint
    }

    ColumnLayout {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: tile.edge
        anchors.topMargin: tile.compact ? 5 : 11
        width: (tile.compact ? parent.width * 0.58 : parent.width) - tile.edge - (tile.compact ? 4 : tile.edge)
        spacing: 0

        RowLayout {
            spacing: tile.compact ? 5 : 7
            Rectangle { implicitWidth: tile.compact ? 6 : 7; implicitHeight: implicitWidth; radius: 4; color: tile.tint }
            Label {
                Layout.fillWidth: !tile.compact
                text: tile.title
                font.pixelSize: tile.compact ? 10 : 11
                font.letterSpacing: tile.compact ? 0.5 : 1.5
                opacity: 0.65
                elide: Text.ElideRight
            }
            Label { visible: tile.compact; text: tile.value; font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { visible: tile.compact; text: tile.unit; font.pixelSize: 10; opacity: 0.55 }
            Item { visible: tile.compact; Layout.fillWidth: true }
        }
        RowLayout {
            visible: !tile.compact
            Layout.topMargin: 4
            spacing: 3
            Label { text: tile.value; font.pixelSize: 28; font.weight: Font.DemiBold }
            Label { text: tile.unit; font.pixelSize: 13; opacity: 0.55; Layout.alignment: Qt.AlignBaseline }
            Item { Layout.fillWidth: true }
        }
        Label {
            Layout.fillWidth: true
            Layout.topMargin: tile.compact ? 3 : 0
            text: tile.detail
            font.pixelSize: tile.compact ? 10 : 11
            opacity: 0.55
            elide: Text.ElideRight
        }
    }
}
