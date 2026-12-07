import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Every choice the app remembers.
Dialog {
    id: dialog

    modal: true
    focus: true
    padding: 24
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
        Keys.onSpacePressed: backend.compact = !backend.compact

        Label { text: qsTr("Settings"); font.pixelSize: 17 }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 62
            radius: Math.min(5, theme.radius)
            color: Qt.alpha(theme.foreground, 0.045)
            border.color: Qt.alpha(theme.foreground, 0.08)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 14

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Label { text: qsTr("Compact layout") }
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Smaller rows and more columns")
                        font.pixelSize: 11
                        opacity: 0.55
                        wrapMode: Text.Wrap
                    }
                }
                Rectangle {
                    implicitWidth: 40
                    implicitHeight: 22
                    radius: theme.radius > 0 ? height / 2 : 0
                    color: backend.compact ? Qt.alpha(theme.accent, 0.35) : Qt.alpha(theme.foreground, 0.1)
                    border.color: backend.compact ? theme.accent : Qt.alpha(theme.foreground, 0.2)

                    Rectangle {
                        y: 3
                        x: backend.compact ? parent.width - width - 3 : 3
                        width: 16
                        height: 16
                        radius: theme.radius > 0 ? 8 : 0
                        color: backend.compact ? theme.accent : Qt.alpha(theme.foreground, 0.65)
                        Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: backend.compact = !backend.compact
            }
        }

        ActionButton {
            Layout.alignment: Qt.AlignRight
            text: qsTr("Done")
            keys: "Esc"
            onClicked: dialog.close()
        }
    }
    onOpened: contentItem.forceActiveFocus()
}
