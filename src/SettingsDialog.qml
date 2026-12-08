import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Every choice the app remembers.
Dialog {
    id: dialog
    readonly property var limits: backend.limits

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

    component Card: Rectangle {
        radius: Math.min(5, theme.radius)
        color: Qt.alpha(theme.foreground, 0.045)
        border.color: Qt.alpha(theme.foreground, 0.08)
        Layout.fillWidth: true
    }

    component SwitchRow: Item {
        id: row
        property string title
        property string detail
        property bool checked
        signal toggled()
        Layout.fillWidth: true
        implicitHeight: Math.max(40, line.implicitHeight)

        RowLayout {
            id: line
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Label { Layout.fillWidth: true; text: row.title; wrapMode: Text.Wrap }
                Label {
                    Layout.fillWidth: true
                    text: row.detail
                    font.pixelSize: 11
                    opacity: 0.55
                    wrapMode: Text.Wrap
                }
            }
            ToggleMark { checked: row.checked }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: row.toggled()
        }
    }

    // Scrolls where the window is too short for all of it.
    contentItem: Flickable {
        id: flick
        implicitHeight: all.implicitHeight
        contentHeight: all.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        focus: true
        ScrollBar.vertical: ThinScrollBar {}
        Keys.onSpacePressed: backend.compact = !backend.compact

    ColumnLayout {
        id: all
        width: flick.width
        spacing: 12
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Label { text: qsTr("Settings"); font.pixelSize: 17 }

        Card {
            implicitHeight: general.implicitHeight + 24
            ColumnLayout {
                id: general
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 8
                SwitchRow {
                    title: qsTr("Compact layout")
                    detail: qsTr("Smaller rows and more columns")
                    checked: backend.compact
                    onToggled: backend.compact = !backend.compact
                }
                SwitchRow {
                    objectName: "shortcutSwitch"
                    visible: backend.shortcutAvailable
                    title: qsTr("Open with Ctrl+Alt+Delete")
                    detail: qsTr("Instead of Omarchy's Close all windows")
                    checked: backend.shortcut
                    onToggled: backend.shortcut = !backend.shortcut
                }
            }
        }

        Card {
            implicitHeight: warnings.implicitHeight + 24
            ColumnLayout {
                id: warnings
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 6

                SwitchRow {
                    objectName: "warningsSwitch"
                    title: qsTr("Warnings")
                    detail: qsTr("About apps that keep using too much")
                    checked: dialog.limits.enabled
                    onToggled: backend.setLimit("enabled", !dialog.limits.enabled)
                }
                Stepper {
                    visible: dialog.limits.enabled
                    label: qsTr("CPU above")
                    shown: dialog.limits.cpu + "%"
                    value: dialog.limits.cpu
                    from: 5
                    to: 95
                    step: 5
                    onChanged: value => backend.setLimit("cpu", value)
                }
                Stepper {
                    visible: dialog.limits.enabled
                    label: qsTr("Memory above")
                    shown: dialog.limits.memory + " GB"
                    value: dialog.limits.memory
                    from: 1
                    to: 64
                    onChanged: value => backend.setLimit("memory", value)
                }
                Stepper {
                    visible: dialog.limits.enabled
                    label: qsTr("For at least")
                    shown: qsTr("%1 min").arg(dialog.limits.minutes)
                    value: dialog.limits.minutes
                    from: 1
                    to: 30
                    onChanged: value => backend.setLimit("minutes", value)
                }
                SwitchRow {
                    visible: dialog.limits.enabled
                    title: qsTr("Quiet during games")
                    detail: qsTr("No warnings while a game fills the screen")
                    checked: dialog.limits.quietGames
                    onToggled: backend.setLimit("quietGames", !dialog.limits.quietGames)
                }
                Label {
                    visible: dialog.limits.enabled && dialog.limits.ignored.length > 0
                    Layout.topMargin: 4
                    text: qsTr("Ignored apps")
                    font.pixelSize: 11
                    opacity: 0.55
                }
                Flow {
                    visible: dialog.limits.enabled && dialog.limits.ignored.length > 0
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: dialog.limits.ignored
                        ActionButton {
                            required property string modelData
                            implicitHeight: 26
                            text: modelData + "  ✕"
                            onClicked: backend.unignore(modelData)
                        }
                    }
                }
            }
        }

        Card {
            implicitHeight: records.implicitHeight + 24
            RowLayout {
                id: records
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10
                SwitchRow {
                    title: qsTr("Record history")
                    detail: qsTr("Kept on this computer for a week")
                    checked: backend.recording
                    onToggled: backend.recording = !backend.recording
                }
                ActionButton { implicitHeight: 28; text: qsTr("Clear"); onClicked: backend.clearHistory() }
            }
        }

        ActionButton {
            Layout.alignment: Qt.AlignRight
            text: qsTr("Done")
            keys: "Esc"
            onClicked: dialog.close()
        }
    }
    }
    onOpened: contentItem.forceActiveFocus()
}
