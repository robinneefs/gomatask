import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A card: a title, an optional note, then its content, with the same space on
// all four sides.
Rectangle {
    id: panel
    property string title
    property string note
    property color tint: theme.accent
    property bool fill: false // the content takes whatever height the card is given
    property bool big: false  // the note is the card's reading
    property bool words: false // ends in a line of text, whose own spacing counts as padding
    default property alias content: body.data
    property bool link: false // a click on the card goes to its tab
    signal opened()

    readonly property int pad: backend.pad
    readonly property int headGap: backend.compact ? 8 : 12
    readonly property color base: theme.colors.dark_background || Qt.darker(theme.background, 1.2)

    Layout.fillWidth: true
    // Letters sit a few pixels inside their line, so lines of text get that much
    // less room than boxes do and every edge looks the same distance away.
    readonly property int leading: 3
    readonly property int foot: words ? pad - leading : pad
    // Too long to share the title's line, the note takes one of its own.
    readonly property bool stacked: note !== "" && name.implicitWidth + reading.implicitWidth + 23 > width - pad * 2
    readonly property int headHeight: stacked ? 34 : 17
    readonly property int bodyTop: pad - leading + headHeight + headGap
    implicitHeight: bodyTop + body.implicitHeight + foot
    radius: Math.min(8, theme.radius)
    // A breath of the card's colour from the top.
    gradient: Gradient {
        GradientStop { position: 0; color: Qt.tint(panel.base, Qt.alpha(panel.tint, 0.07)) }
        GradientStop { position: 1; color: panel.base }
    }
    border.color: link && over.containsMouse ? Qt.alpha(tint, 0.45) : Qt.alpha(theme.foreground, 0.08)

    // Under the content, so what is in the card keeps its own clicks.
    MouseArea {
        id: over
        anchors.fill: parent
        z: -1
        enabled: panel.link
        hoverEnabled: true
        cursorShape: panel.link ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: panel.opened()
    }

    GridLayout {
        id: head
        x: panel.pad
        y: panel.pad - panel.leading
        width: panel.width - panel.pad * 2
        height: panel.headHeight // the same with or without a large reading, so cards line up
        columns: panel.stacked ? 2 : 3
        columnSpacing: 8
        rowSpacing: 0
        Rectangle {
            implicitWidth: 7
            implicitHeight: 7
            radius: 4
            color: panel.tint
            Rectangle { anchors.centerIn: parent; width: 11; height: 11; radius: 6; color: Qt.alpha(panel.tint, 0.14) }
        }
        Label {
            id: name
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: panel.title
            font.pixelSize: 11
            font.letterSpacing: 1
            opacity: 0.7
            elide: Text.ElideRight
        }
        Item { visible: panel.stacked; implicitWidth: 7 }
        Value {
            id: reading
            Layout.fillWidth: panel.stacked
            Layout.maximumWidth: panel.width - panel.pad * 2 - 15
            text: panel.note
            elide: Text.ElideRight
            font.pixelSize: panel.big ? 14 : 11
            font.weight: panel.big ? Font.DemiBold : Font.Normal
            color: panel.big ? panel.tint : theme.foreground
            opacity: panel.big ? 1 : 0.55
        }
    }
    ColumnLayout {
        id: body
        x: panel.pad
        y: panel.bodyTop
        width: panel.width - panel.pad * 2
        height: panel.fill ? panel.height - panel.bodyTop - panel.foot : implicitHeight
        spacing: 6
    }
}
