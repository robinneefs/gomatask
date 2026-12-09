import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Every part of the computer in detail, to read or to copy.
Item {
    id: view
    required property var format

    // Serial numbers and addresses stay out of the screen and the clipboard
    // until asked for, since a spec sheet is often pasted where others read it.
    property bool secrets: false
    readonly property var sections: units.specs
    readonly property int gap: backend.pad
    readonly property int across: width < 640 ? 1 : width < 1100 ? 2 : 3
    readonly property bool anyHidden: sections.some(s => s.rows.some(r => r.secret))

    // Sections go to whichever column is shortest, so the columns end together.
    readonly property var columns: {
        const result = [], heights = []
        for (let i = 0; i < across; ++i) { result.push([]); heights.push(0) }
        for (const section of sections) {
            const lines = section.rows.filter(row => secrets || !row.secret)
            if (lines.length === 0 && section.id !== "memory") continue
            let at = 0
            for (let i = 1; i < across; ++i) if (heights[i] < heights[at]) at = i
            result[at].push(section)
            heights[at] += 4 + lines.reduce((sum, row) => sum + (row.value.length > 60 ? 1 + Math.ceil(row.value.length / 60) : 1), 0)
        }
        return result
    }

    function copyAll() { backend.copy(units.specsText("", secrets), qsTr("the hardware details")) }

    onVisibleChanged: if (visible) units.refreshSpecs()
    Component.onCompleted: if (visible) units.refreshSpecs()

    function tintOf(id) {
        return id === "cpu" ? theme.colors.blue || theme.accent
             : id === "memory" ? theme.colors.magenta || theme.accent
             : id === "graphics" || id === "displays" ? theme.colors.green || theme.accent
             : id === "storage" ? theme.colors.yellow || theme.accent
             : id === "network" ? theme.colors.cyan || theme.accent : theme.accent
    }

    Label {
        anchors.centerIn: parent
        visible: view.sections.length === 0
        text: qsTr("Reading…")
        opacity: 0.5
    }

    Flickable {
        id: flick
        visible: view.sections.length > 0
        anchors.fill: parent
        contentHeight: page.height + view.gap * 2
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ThinScrollBar {}

        ColumnLayout {
            id: page
            x: view.gap
            y: view.gap
            width: flick.width - view.gap * 2
            spacing: view.gap

            Flow {
                Layout.fillWidth: true
                spacing: 8
                ActionButton {
                    objectName: "copyAll"
                    implicitHeight: backend.compact ? 26 : 32
                    text: qsTr("Copy everything")
                    onClicked: view.copyAll()
                }
                ActionButton {
                    objectName: "showSecrets"
                    implicitHeight: backend.compact ? 26 : 32
                    visible: view.anyHidden
                    text: view.secrets ? qsTr("Hide serial numbers") : qsTr("Show serial numbers")
                    checked: view.secrets
                    onClicked: view.secrets = !view.secrets
                }
                ActionButton {
                    implicitHeight: backend.compact ? 26 : 32
                    text: qsTr("Read again")
                    onClicked: units.refreshSpecs()
                }
                Label {
                    width: Math.min(implicitWidth, page.width)
                    wrapMode: Text.Wrap
                    topPadding: 4
                    leftPadding: 4
                    text: view.anyHidden && !view.secrets ? qsTr("Click a value to copy it. Serial numbers and addresses are hidden.")
                                                         : qsTr("Click a value to copy it.")
                    opacity: 0.55
                    font.pixelSize: 11
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: view.gap
                Repeater {
                    model: view.columns
                    ColumnLayout {
                        id: column
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.alignment: Qt.AlignTop
                        spacing: view.gap

                        Repeater {
                            model: column.modelData
                            Panel {
                                id: card
                                required property var modelData
                                readonly property var lines: modelData.rows.filter(row => view.secrets || !row.secret)
                                objectName: "specs-" + modelData.id
                                title: modelData.title
                                tint: view.tintOf(modelData.id)
                                Layout.fillWidth: true

                                Repeater {
                                    model: card.lines
                                    RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 12
                                        Label {
                                            Layout.alignment: Qt.AlignTop
                                            Layout.preferredWidth: Math.min(160, card.width * 0.36)
                                            textFormat: Text.PlainText
                                            text: parent.modelData.name
                                            wrapMode: Text.Wrap
                                            opacity: 0.55
                                        }
                                        Value {
                                            Layout.alignment: Qt.AlignTop
                                            Layout.fillWidth: true
                                            text: parent.modelData.value
                                            wrapMode: Text.Wrap
                                        }
                                    }
                                }
                                // Only root can read the modules, so they are asked for.
                                ActionButton {
                                    objectName: "readModules"
                                    visible: card.modelData.id === "memory" && !units.modulesRead
                                    implicitHeight: backend.compact ? 26 : 32
                                    enabled: !units.modulesBusy
                                    text: units.modulesBusy ? qsTr("Waiting for your password…") : qsTr("Read the memory modules")
                                    tip: qsTr("Asks for your password: only an administrator can read them")
                                    onClicked: units.readModules()
                                }
                                ActionButton {
                                    Layout.alignment: Qt.AlignRight
                                    implicitHeight: 22
                                    small: true
                                    text: qsTr("Copy these")
                                    onClicked: backend.copy(units.specsText(card.modelData.id, view.secrets),
                                                            qsTr("%1 details").arg(card.modelData.title.toLowerCase()))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
