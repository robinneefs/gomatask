import QtQuick

// The picture of an on and off switch; whoever holds it handles the click.
Rectangle {
    id: toggle
    property bool checked: false

    implicitWidth: 40
    implicitHeight: 22
    radius: theme.radius > 0 ? height / 2 : 0
    color: checked ? Qt.alpha(theme.accent, 0.35) : Qt.alpha(theme.foreground, 0.1)
    border.color: checked ? theme.accent : Qt.alpha(theme.foreground, 0.2)

    Rectangle {
        y: 3
        x: toggle.checked ? parent.width - width - 3 : 3
        width: 16
        height: 16
        radius: theme.radius > 0 ? 8 : 0
        color: toggle.checked ? theme.accent : Qt.alpha(theme.foreground, 0.65)
        Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }
}
