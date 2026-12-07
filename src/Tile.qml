import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A tab that shows at a glance what is behind it. Compact, it is a short strip
// with the graph beside the number.
Rectangle {
    id: tile
    property string title
    property string value
    property string unit
    property string detail
    property string note // a second line, where there is no graph
    property bool graph: true
    property color tint
    property var values: []
    property real maximum: 100
    property bool current: false
    signal clicked()

    readonly property bool compact: backend.compact
    readonly property int edge: compact ? 8 : 13
    // Too little room beside the name: the number goes under it instead.
    readonly property bool narrow: compact && width < 168

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: compact ? 54 : 116
    radius: theme.radius
    color: current ? Qt.tint(theme.background, Qt.alpha(tint, 0.13))
                   : theme.colors.dark_background || Qt.darker(theme.background, 1.2)
    border.color: current ? Qt.alpha(tint, 0.75) : Qt.alpha(theme.foreground, hover.hovered ? 0.22 : 0.07)
    opacity: current || hover.hovered ? 1 : 0.82
    activeFocusOnTab: false
    clip: true
    Accessible.role: Accessible.PageTab
    Accessible.name: title

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: tile.clicked() }

    Graph {
        visible: tile.graph && !tile.narrow
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        anchors.bottomMargin: tile.current ? 3 : 1
        width: tile.compact ? parent.width * 0.42 : parent.width - 2
        height: tile.compact ? parent.height - 10 : parent.height - 86
        values: tile.values
        maximum: tile.maximum
        color: tile.tint
    }

    // Says which tab is open, also to someone who can't tell the colors apart.
    Rectangle {
        visible: tile.current
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 3
        color: tile.tint
    }

    ColumnLayout {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: tile.edge
        anchors.topMargin: tile.compact ? 5 : 11
        width: (tile.compact && tile.graph && !tile.narrow ? parent.width * 0.58 : parent.width) - tile.edge - 4
        spacing: 0

        RowLayout {
            spacing: tile.compact ? 5 : 7
            Rectangle { implicitWidth: tile.compact ? 6 : 7; implicitHeight: implicitWidth; radius: 4; color: tile.tint }
            Label {
                Layout.fillWidth: !tile.compact
                text: tile.title
                font.pixelSize: tile.compact ? 10 : 11
                font.letterSpacing: tile.compact ? 0.5 : 1.5
                font.bold: tile.current
                opacity: tile.current ? 1 : 0.65
                elide: Text.ElideRight
            }
            Label { visible: tile.compact && !tile.narrow; text: tile.value; font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { visible: tile.compact && !tile.narrow; text: tile.unit; font.pixelSize: 10; opacity: 0.55 }
            Item { visible: tile.compact; Layout.fillWidth: true }
        }
        RowLayout {
            visible: !tile.compact || tile.narrow
            Layout.topMargin: tile.narrow ? 2 : 4
            spacing: 3
            Label { text: tile.value; font.pixelSize: tile.narrow ? 15 : 28; font.weight: Font.DemiBold }
            Label { text: tile.unit; font.pixelSize: 13; opacity: 0.55; Layout.alignment: Qt.AlignBaseline }
            Item { Layout.fillWidth: true }
        }
        Label {
            Layout.fillWidth: true
            Layout.topMargin: tile.compact ? 3 : 0
            visible: !tile.narrow
            textFormat: Text.PlainText
            text: tile.detail
            font.pixelSize: tile.compact ? 10 : 11
            opacity: 0.55
            elide: Text.ElideRight
        }
        Label {
            Layout.fillWidth: true
            Layout.topMargin: 7
            visible: !tile.compact && tile.note !== ""
            textFormat: Text.PlainText
            text: tile.note
            font.pixelSize: 11
            opacity: 0.55
            elide: Text.ElideRight
        }
    }
}
