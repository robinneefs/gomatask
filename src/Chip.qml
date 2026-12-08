import QtQuick
import QtQuick.Controls

// A small choice of one among a few, named for what is chosen now.
Rectangle {
    id: chip
    property var options: [] // {value, label}
    property var current
    signal chosen(var value)

    readonly property string shown: {
        const found = options.find(option => option.value === current)
        return found ? found.label : ""
    }

    implicitWidth: label.implicitWidth + 14
    implicitHeight: 18
    radius: Math.min(4, theme.radius)
    color: Qt.alpha(theme.foreground, area.containsMouse || menu.visible ? 0.13 : 0.06)

    Label { id: label; anchors.centerIn: parent; text: chip.shown + "  ▾"; font.pixelSize: 10; opacity: 0.75 }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: menu.popup(chip, 0, chip.height + 2)
    }
    Menu {
        id: menu
        implicitWidth: 120
        padding: 4
        enter: null
        exit: null
        background: Rectangle {
            color: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.08))
            border.color: Qt.alpha(theme.foreground, 0.22)
            radius: theme.radius
        }
        Repeater {
            model: chip.options
            MenuItem {
                id: entry
                required property var modelData
                implicitWidth: menu.availableWidth
                implicitHeight: 24
                padding: 0
                indicator: null
                HoverHandler { id: aim; cursorShape: Qt.PointingHandCursor }
                background: Rectangle {
                    radius: Math.min(4, theme.radius)
                    color: entry.highlighted || aim.hovered ? Qt.alpha(theme.accent, 0.3) : "transparent"
                }
                contentItem: Label {
                    leftPadding: 10
                    verticalAlignment: Text.AlignVCenter
                    text: entry.modelData.label + (entry.modelData.value === chip.current ? "  ✓" : "")
                    font.pixelSize: 11
                }
                onTriggered: chip.chosen(entry.modelData.value)
            }
        }
    }
}
