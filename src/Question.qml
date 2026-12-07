import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A yes or no before something that is hard to take back.
Dialog {
    id: dialog
    property string heading
    property string detail
    property var accept: null

    function ask(heading_, detail_, accept_) {
        heading = heading_
        detail = detail_
        accept = accept_
        open()
    }
    function go() {
        if (accept) accept()
        close()
    }

    modal: true
    focus: true
    padding: 24
    topPadding: 24
    bottomPadding: 24
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.25 : 0.55) }
    background: Rectangle {
        color: theme.background
        border.color: theme.colors.selection || Qt.alpha(theme.foreground, 0.2)
        radius: theme.radius
    }
    contentItem: ColumnLayout {
        spacing: 14
        focus: true
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        Keys.onReturnPressed: dialog.go()
        Keys.onEnterPressed: dialog.go()

        Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: dialog.heading; font.pixelSize: 17; wrapMode: Text.Wrap }
        Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: dialog.detail; opacity: 0.7; wrapMode: Text.Wrap }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 8
            ActionButton { text: qsTr("Cancel"); keys: "Esc"; onClicked: dialog.close() }
            ActionButton { danger: true; solid: true; keys: "Enter"; text: qsTr("Go ahead"); onClicked: dialog.go() }
        }
    }
    onOpened: contentItem.forceActiveFocus()
}
