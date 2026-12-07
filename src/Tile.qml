import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One part of the machine. A tile with a sortKey orders the list when clicked.
Rectangle {
    id: tile
    property string title
    property string value
    property string unit
    property string detail
    property string sortKey
    property color tint
    property alias values: graph.values
    property alias maximum: graph.maximum
    readonly property bool active: sortKey !== "" && backend.sortKey === sortKey

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 124
    radius: theme.radius
    color: theme.colors.dark_background || Qt.darker(theme.background, 1.2)
    border.color: active ? Qt.alpha(tint, 0.55) : Qt.alpha(theme.foreground, hover.hovered && sortKey ? 0.18 : 0.07)

    HoverHandler { id: hover; cursorShape: tile.sortKey ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { enabled: tile.sortKey !== ""; onTapped: if (!tile.active) backend.sortBy(tile.sortKey) }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 1
        spacing: 0

        RowLayout {
            Layout.leftMargin: 13
            Layout.rightMargin: 13
            Layout.topMargin: 11
            spacing: 7
            Rectangle { implicitWidth: 7; implicitHeight: 7; radius: 4; color: tile.tint }
            Label {
                Layout.fillWidth: true
                text: tile.title
                font.pixelSize: 11
                font.letterSpacing: 1.5
                opacity: 0.65
                elide: Text.ElideRight
            }
        }
        RowLayout {
            Layout.leftMargin: 13
            Layout.rightMargin: 13
            Layout.topMargin: 4
            spacing: 3
            Label { text: tile.value; font.pixelSize: 28; font.weight: Font.DemiBold }
            Label { text: tile.unit; font.pixelSize: 13; opacity: 0.55; Layout.alignment: Qt.AlignBaseline }
            Item { Layout.fillWidth: true }
        }
        Label {
            Layout.fillWidth: true
            Layout.leftMargin: 13
            Layout.rightMargin: 13
            text: tile.detail
            font.pixelSize: 11
            opacity: 0.55
            elide: Text.ElideRight
        }
        Graph {
            id: graph
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 4
            color: tile.tint
        }
    }
}
