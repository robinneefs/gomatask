import QtQuick
import QtQuick.Controls

// The app's own icon, or its first letter where it has none.
Item {
    id: root
    property string icon
    property string name

    implicitWidth: 18
    implicitHeight: 18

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
        radius: Math.min(4, theme.radius)
        color: theme.colors.lighter_background || theme.colors.selection || "#444444"

        Label {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.name.charAt(0).toUpperCase()
            font.pixelSize: Math.round(root.height * 0.6)
            opacity: 0.8
        }
    }
}
