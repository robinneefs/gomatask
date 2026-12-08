import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// What is using a port, or keeping a file or a drive busy.
Dialog {
    id: dialog
    property var answer: ({})
    readonly property var results: answer.results || []
    property bool waiting: false
    signal showApp(string key)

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

    function go() { waiting = false; answer = backend.find(query.text) }

    Connections {
        target: backend
        function onFound(result) {
            if (!dialog.waiting) return
            dialog.waiting = false
            dialog.answer = result
        }
    }

    contentItem: ColumnLayout {
        spacing: 12
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Label { text: qsTr("What is using it?"); font.pixelSize: 17 }
        RowLayout {
            spacing: 8
            Field {
                id: query
                objectName: "findQuery"
                Layout.fillWidth: true
                placeholder: qsTr("A port such as 3000, or a file, folder or drive")
                onAccepted: dialog.go()
                onEdited: { dialog.answer = ({}); dialog.waiting = false }
            }
            ActionButton { implicitHeight: 32; text: qsTr("Look"); checked: true; enabled: query.text.trim() !== ""; onClicked: dialog.go() }
        }
        Label {
            objectName: "findMessage"
            Layout.fillWidth: true
            visible: text !== ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            opacity: 0.7
            text: dialog.waiting ? qsTr("Waiting for your password…") : dialog.answer.message || ""
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 280)
            visible: dialog.results.length > 0
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: dialog.results.length
            ScrollBar.vertical: ThinScrollBar {}
            delegate: Rectangle {
                id: row
                required property int index
                readonly property var hit: dialog.results[index] || ({})
                width: ListView.view.width
                height: 48
                radius: Math.min(5, theme.radius)
                color: Qt.alpha(theme.foreground, over.containsMouse && hit.key ? 0.1 : 0.045)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12
                    AppIcon { implicitWidth: 22; implicitHeight: 22; icon: row.hit.icon || ""; name: row.hit.name || "" }
                    ColumnLayout {
                        spacing: 0
                        Label {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: (row.hit.name || "") + "  " + (row.hit.pid || "")
                            elide: Text.ElideRight
                        }
                        Label {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: row.hit.what || ""
                            font.pixelSize: 10
                            opacity: 0.55
                            elide: Text.ElideMiddle
                        }
                    }
                    Label { visible: !!row.hit.key; text: "›"; font.pixelSize: 16; opacity: 0.55 }
                }
                MouseArea {
                    id: over
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !!row.hit.key
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { dialog.showApp(row.hit.key); dialog.close() }
                }
            }
        }
        RowLayout {
            spacing: 8
            ActionButton {
                objectName: "findAsAdministrator"
                visible: dialog.answer.more === true && !dialog.waiting
                text: qsTr("Look with my password")
                onClicked: { dialog.waiting = true; backend.findAsAdministrator(query.text) }
            }
            Item { Layout.fillWidth: true }
            ActionButton { text: qsTr("Close"); keys: "Esc"; onClicked: dialog.close() }
        }
    }
    onOpened: { answer = ({}); waiting = false; query.take() }
}
