import QtQuick
import QtQuick.Controls

// One line to type in.
Rectangle {
    id: field
    property alias text: input.text
    property string placeholder
    signal accepted()
    signal edited()

    // Focuses it with what was there selected, ready to be typed over.
    function take() { input.forceActiveFocus(); input.selectAll() }

    implicitHeight: 32
    radius: Math.min(5, theme.radius)
    color: theme.colors.darker_background || Qt.darker(theme.background, 1.3)
    border.color: input.activeFocus ? theme.accent : Qt.alpha(theme.foreground, 0.09)

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        color: theme.foreground
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        clip: true
        onAccepted: field.accepted()
        onTextEdited: field.edited()
    }
    Label {
        anchors.fill: input
        verticalAlignment: Text.AlignVCenter
        visible: input.text === ""
        text: field.placeholder
        opacity: 0.45
        elide: Text.ElideRight
    }
}
