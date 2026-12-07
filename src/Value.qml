import QtQuick
import QtQuick.Controls

// A number that can be taken along: a click copies it. Text without a number
// in it is only text.
Label {
    id: value
    property string copy: text
    readonly property bool live: /[0-9]/.test(copy)

    textFormat: Text.PlainText
    font.underline: area.containsMouse

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -2
        enabled: value.live
        visible: value.live
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: backend.copy(value.copy)
    }
}
