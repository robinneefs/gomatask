import QtQuick
import QtQuick.Controls

// A slim bar, there only when the list doesn't fit, wider under the pointer.
ScrollBar {
    id: bar
    policy: size < 1 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
    visible: size < 1
    padding: 2
    minimumSize: 0.08
    // Empty rather than absent: the Material style animates it.
    background: Item {}
    contentItem: Rectangle {
        implicitWidth: bar.hovered || bar.pressed ? 7 : 4
        radius: width / 2
        color: Qt.alpha(theme.foreground, bar.pressed ? 0.45 : bar.hovered ? 0.35 : 0.18)
    }
}
