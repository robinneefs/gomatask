import QtQuick
import QtQuick.Controls

// The app's own icon, or its first letter on a color of its own.
Item {
    id: root
    property string icon
    property string name

    readonly property color tint: {
        const palette = ["blue", "magenta", "green", "cyan", "yellow", "red"]
        let sum = 0
        for (let i = 0; i < name.length; ++i)
            sum = (sum * 31 + name.charCodeAt(i)) % 9973
        return theme.colors[palette[sum % palette.length]] || theme.accent
    }

    implicitWidth: 20
    implicitHeight: 20

    Image {
        id: image
        anchors.fill: parent
        sourceSize: Qt.size(root.width * 2, root.height * 2)
        source: root.icon !== "" ? "image://icon/" + root.icon : ""
        fillMode: Image.PreserveAspectFit
    }
    Rectangle {
        anchors.fill: parent
        visible: image.status !== Image.Ready || image.implicitWidth === 0
        radius: Math.min(5, theme.radius)
        color: Qt.alpha(root.tint, 0.18)

        Label {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.name.charAt(0).toUpperCase()
            color: root.tint
            font.pixelSize: Math.round(root.height * 0.6)
            font.bold: true
        }
    }
}
