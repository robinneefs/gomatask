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

    property bool compact: backend.compact
    readonly property int edge: narrow ? 8 : backend.pad
    // Too little room beside the name: the number goes under it instead.
    readonly property bool narrow: compact && (width < 150
        || name.implicitWidth + bigger.implicitWidth + after.implicitWidth + 26 + backend.pad * 2 > width)

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: compact ? 56 : 132
    radius: Math.min(8, theme.radius)
    readonly property color base: theme.background
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.tint(tile.base, Qt.alpha(tile.tint, tile.current ? 0.24 : 0.07)) }
        GradientStop { position: 1; color: Qt.tint(tile.base, Qt.alpha(tile.tint, tile.current ? 0.08 : 0)) }
    }
    border.color: current ? Qt.alpha(tint, 0.75) : Qt.alpha(theme.foreground, hover.hovered ? 0.22 : 0.07)
    opacity: current || hover.hovered ? 1 : 0.82
    activeFocusOnTab: false
    clip: true
    Accessible.role: Accessible.PageTab
    Accessible.name: title

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: tile.clicked() }

    Graph {
        // Compact, it sits beside the name and number, or beside the line below
        // them when those leave no room, and never takes more than a third.
        readonly property real beside: parent.width - head.implicitWidth - tile.edge * 2 - 4
        readonly property bool under: tile.compact && beside < 28
        readonly property real room: under ? parent.width - line.implicitWidth - tile.edge * 2 - 4 : beside

        visible: tile.graph && !tile.narrow && width >= 20
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: tile.compact ? tile.edge - 4 : tile.edge - 5
        anchors.bottomMargin: tile.edge
        width: tile.compact ? Math.min(parent.width * 0.33, room) : parent.width - tile.edge * 2 + 5
        height: !tile.compact ? parent.height - 82 - tile.edge
              : under ? parent.height / 2 - tile.edge + 2 : parent.height - tile.edge * 2
        values: tile.values
        maximum: tile.maximum
        color: tile.tint
        dot: true
        // Only the shape matters here.
        guides: false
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
        anchors.leftMargin: tile.edge
        y: tile.compact ? Math.round((tile.height - height) / 2) : tile.edge
        // Beside a graph the lines keep to the left of it, but never so far that
        // the name and number don't fit.
        width: Math.min(parent.width - tile.edge - 4,
                        tile.compact && tile.graph && !tile.narrow ? Math.max(head.implicitWidth, parent.width * 0.68 - tile.edge - 4) : parent.width)
        spacing: 0

        RowLayout {
            id: head
            spacing: tile.compact ? 5 : 7
            Rectangle { implicitWidth: tile.compact ? 6 : 7; implicitHeight: implicitWidth; radius: 4; color: tile.tint }
            Label {
                id: name
                Layout.fillWidth: !tile.compact || tile.narrow
                text: tile.title
                font.pixelSize: tile.compact ? 10 : 11
                font.letterSpacing: tile.compact ? 0.5 : 1.5
                font.bold: tile.current
                opacity: tile.current ? 1 : 0.65
                elide: Text.ElideRight
            }
            Label { id: bigger; visible: tile.compact && !tile.narrow; text: tile.value; font.pixelSize: 14; font.weight: Font.DemiBold }
            Label { id: after; visible: tile.compact && !tile.narrow; text: tile.unit; font.pixelSize: 10; opacity: 0.55 }
            Item { visible: tile.compact && !tile.narrow; Layout.fillWidth: true }
        }
        RowLayout {
            visible: !tile.compact || tile.narrow
            Layout.topMargin: tile.narrow ? 2 : 4
            spacing: 3
            Label {
                id: figure
                text: tile.value
                // A long number is set smaller rather than run out of the card.
                font.pixelSize: tile.narrow ? 15 : large.advanceWidth + 45 > tile.width - tile.edge * 2 ? 20 : 28
                font.weight: Font.DemiBold
                TextMetrics { id: large; text: tile.value; font.family: figure.font.family; font.pixelSize: 28; font.weight: Font.DemiBold }
            }
            Label {
                // In the smallest cards a long unit goes before the number is cut.
                visible: !tile.narrow || figure.implicitWidth + implicitWidth + 3 <= tile.width - tile.edge * 2
                text: tile.unit
                font.pixelSize: tile.narrow ? 10 : 13
                opacity: 0.55
                Layout.alignment: Qt.AlignBaseline
            }
            Item { Layout.fillWidth: true }
        }
        Label {
            id: line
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
