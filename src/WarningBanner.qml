import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The worst app that has been over a limit for a while.
Rectangle {
    id: banner
    required property var format
    readonly property var hogs: backend.hogs
    readonly property var hog: hogs.length ? hogs[0] : null
    readonly property color red: theme.colors.red || "#f38ba8"
    signal show(string key)
    signal end(string key)

    visible: hog !== null
    implicitHeight: backend.compact ? 30 : 42
    radius: Math.min(5, theme.radius)
    color: Qt.alpha(red, 0.12)

    Rectangle { anchors.left: parent.left; width: 3; height: parent.height; color: banner.red }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: backend.pad
        anchors.rightMargin: 5
        spacing: 8

        Label { text: ""; color: banner.red }
        Label {
            objectName: "warningText"
            Layout.fillWidth: true
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: banner.red
            text: {
                if (!banner.hog) return ""
                const time = banner.format.duration(banner.hog.seconds)
                const first = banner.hog.kind === "cpu"
                    ? qsTr("%1 has been using %2 of the CPU for %3").arg(banner.hog.name).arg(banner.format.percent(banner.hog.value)).arg(time)
                    : qsTr("%1 has been using %2 of memory for %3").arg(banner.hog.name).arg(banner.format.bytes(banner.hog.value)).arg(time)
                return banner.hogs.length > 1 ? first + "  " + qsTr("+%1 more").arg(banner.hogs.length - 1) : first
            }
        }
        ActionButton {
            implicitHeight: banner.height - 10
            text: qsTr("Show")
            onClicked: banner.show(banner.hog.key)
        }
        ActionButton {
            implicitHeight: banner.height - 10
            text: qsTr("Ignore")
            onClicked: backend.ignore(banner.hog.process)
        }
        ActionButton {
            implicitHeight: banner.height - 10
            danger: true
            solid: true
            text: qsTr("End")
            onClicked: banner.end(banner.hog.key)
        }
    }
}
