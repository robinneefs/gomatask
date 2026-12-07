import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1280
    height: 800
    minimumWidth: 720
    minimumHeight: 520
    visible: true
    title: "GomaTask"
    color: theme.background
    font.family: "monospace"
    font.pixelSize: 13

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color line: theme.colors.lighter_background || theme.colors.selection || "#333333"
    readonly property bool wide: width >= 1000
    readonly property bool typing: search.activeFocus
    readonly property bool asking: confirm.visible
    readonly property var stats: backend.stats
    readonly property var history: backend.history

    // Column widths, shared by the heading and the rows.
    readonly property int cpuWidth: 140
    readonly property int memoryWidth: 90
    readonly property int gpuWidth: 60
    readonly property int diskWidth: width >= 860 ? 100 : 0

    QtObject {
        id: fmt
        function number(value, decimals) {
            translator.language
            return Number(value || 0).toLocaleString(Qt.locale(), 'f', decimals)
        }
        function bytes(value) {
            if (value >= 1073741824) return number(value / 1073741824, 1) + " GB"
            if (value >= 1048576) return number(value / 1048576, 0) + " MB"
            return number((value || 0) / 1024, 0) + " KB"
        }
        function rate(value) { return number((value || 0) / 1048576, 1) + " MB/s" }
        function percent(value) { return number(value, 1) + "%" }
        function duration(seconds) {
            const minutes = Math.floor((seconds || 0) / 60)
            const hours = Math.floor(minutes / 60)
            if (hours >= 24) return qsTr("%1d %2h").arg(Math.floor(hours / 24)).arg(hours % 24)
            if (hours >= 1) return qsTr("%1h %2m").arg(hours).arg(minutes % 60)
            return qsTr("%1 min").arg(minutes)
        }
    }

    // Ending something always asks first; suspending can be undone, so it
    // doesn't, unless the desktop depends on it.
    function act(action, pid) {
        const info = backend.selected
        if (info.id === undefined || !info.own || info.self || asking) return
        const target = backend.target(pid)
        if (target.count === undefined) return
        if (action === "resume" || (action === "suspend" && !target.critical)) {
            backend.send(target, action)
            return
        }
        confirm.action = action
        confirm.target = target
        confirm.open()
    }

    Shortcut { sequence: "?"; enabled: !win.typing && !win.asking; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing && !win.asking; onActivated: Qt.quit() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "/"; enabled: !win.typing && !win.asking; onActivated: search.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+F"; enabled: !win.asking; onActivated: search.forceActiveFocus() }
    Shortcut {
        sequence: "Escape"
        enabled: !win.asking && !help.visible
        onActivated: { search.text = ""; list.forceActiveFocus() }
    }
    Shortcut { sequence: "Space"; enabled: !win.typing && !win.asking; onActivated: backend.paused = !backend.paused }
    Shortcut { sequence: "Down"; enabled: !win.asking; onActivated: { backend.selectOffset(1); list.reveal() } }
    Shortcut { sequence: "Up"; enabled: !win.asking; onActivated: { backend.selectOffset(-1); list.reveal() } }
    Shortcut { sequence: "S"; enabled: !win.typing && !win.asking; onActivated: win.act(backend.selected.suspended ? "resume" : "suspend", 0) }
    Shortcut { sequence: "Delete"; enabled: !win.typing && !win.asking; onActivated: win.act("end", 0) }
    Shortcut { sequence: "Shift+Delete"; enabled: !win.typing && !win.asking; onActivated: win.act("kill", 0) }
    Shortcut { sequence: "Tab"; enabled: !win.asking; onActivated: backend.view = backend.view === "all" ? "apps" : backend.view === "apps" ? "background" : "all" }
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: backend.sortBy("cpu") }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: backend.sortBy("memory") }
    Shortcut { sequence: "3"; enabled: !win.typing; onActivated: backend.sortBy("gpu") }
    Shortcut { sequence: "4"; enabled: !win.typing; onActivated: backend.sortBy("disk") }
    Shortcut { sequence: "5"; enabled: !win.typing; onActivated: backend.sortBy("name") }

    component Heading: Label {
        property string key
        property string title
        text: title + (backend.sortKey === key ? (backend.descending ? " ↓" : " ↑") : "")
        color: backend.sortKey === key ? theme.accent : theme.foreground
        opacity: backend.sortKey === key ? 1 : 0.6
        font.pixelSize: 11
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        Layout.fillHeight: true
        MouseArea { anchors.fill: parent; onClicked: backend.sortBy(parent.key) }
    }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Search, which kind of thing to list, and pause.
            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 10
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Math.min(4, theme.radius)
                    color: theme.colors.darker_background || Qt.darker(theme.background, 1.3)
                    border.color: search.activeFocus ? theme.accent : win.line

                    TextInput {
                        id: search
                        objectName: "search"
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.foreground
                        selectionColor: theme.accent
                        selectedTextColor: theme.accentForeground
                        clip: true
                        onTextChanged: backend.filter = text
                        onAccepted: list.forceActiveFocus()
                    }
                    Label {
                        anchors.fill: search
                        verticalAlignment: Text.AlignVCenter
                        visible: search.text === ""
                        text: qsTr("Filter by name, PID or command   /")
                        opacity: 0.5
                    }
                }
                Row {
                    Repeater {
                        model: [
                            { key: "all", label: qsTr("All") },
                            { key: "apps", label: qsTr("Apps") },
                            { key: "background", label: qsTr("Background") }
                        ]
                        delegate: ActionButton {
                            required property var modelData
                            text: modelData.label
                            radius: 0
                            color: backend.view === modelData.key ? Qt.alpha(theme.accent, 0.25) : win.line
                            onClicked: backend.view = modelData.key
                        }
                    }
                }
                ActionButton {
                    implicitWidth: 150
                    text: backend.paused ? qsTr("Paused") : qsTr("Pause")
                    keys: "Space"
                    color: backend.paused ? Qt.alpha(theme.colors.yellow || theme.accent, 0.3) : win.line
                    onClicked: backend.paused = !backend.paused
                }
            }

            // The machine at a glance.
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                Layout.bottomMargin: 12
                spacing: 8

                Tile {
                    title: "CPU"
                    tint: theme.colors.blue || theme.accent
                    value: fmt.number(win.stats.cpu, 0) + "%"
                    detail: [win.stats.cpuTemperature >= 0 ? fmt.number(win.stats.cpuTemperature, 0) + " °C" : "",
                             win.stats.cpuGHz >= 0 ? fmt.number(win.stats.cpuGHz, 1) + " GHz" : ""].filter(s => s).join(" · ")
                    values: win.history.cpu || []
                }
                Tile {
                    title: qsTr("MEMORY")
                    tint: theme.colors.magenta || theme.accent
                    value: fmt.number(win.stats.memoryTotal ? 100 * win.stats.memoryUsed / win.stats.memoryTotal : 0, 0) + "%"
                    detail: fmt.number((win.stats.memoryUsed || 0) / 1073741824, 1) + " / " + fmt.bytes(win.stats.memoryTotal)
                    values: win.history.memory || []
                }
                Tile {
                    title: "GPU"
                    tint: theme.colors.green || theme.accent
                    value: win.stats.hasGpu ? fmt.number(win.stats.gpu, 0) + "%" : "—"
                    detail: win.stats.hasGpu ? fmt.number(win.stats.gpuTemperature, 0) + " °C · " + fmt.bytes(win.stats.vramUsed)
                                             : qsTr("No NVIDIA readings")
                    values: win.history.gpu || []
                }
                Tile {
                    title: qsTr("DISK")
                    tint: theme.colors.yellow || theme.accent
                    value: fmt.number(((win.stats.diskRead || 0) + (win.stats.diskWrite || 0)) / 1048576, 1)
                    detail: qsTr("MB/s · %1% full").arg(fmt.number(win.stats.diskFull, 0))
                    values: win.history.disk || []
                    maximum: Math.max(5242880, ...(win.history.disk || []))
                }
                Tile {
                    title: qsTr("NETWORK")
                    tint: theme.colors.cyan || theme.accent
                    value: fmt.number((win.stats.netDown || 0) / 1048576, 1)
                    detail: qsTr("MB/s down · %1 up").arg(fmt.number((win.stats.netUp || 0) / 1048576, 1))
                    values: win.history.network || []
                    maximum: Math.max(1048576, ...(win.history.network || []))
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 16
                        Layout.preferredHeight: 30
                        Layout.maximumHeight: 30
                        spacing: 12

                        Heading { key: "name"; title: qsTr("Name"); Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft }
                        Heading { key: "cpu"; title: "CPU"; Layout.preferredWidth: win.cpuWidth }
                        Heading { key: "memory"; title: qsTr("Memory"); Layout.preferredWidth: win.memoryWidth }
                        Heading { key: "gpu"; title: "GPU"; Layout.preferredWidth: win.gpuWidth }
                        Heading { key: "disk"; title: qsTr("Disk"); Layout.preferredWidth: win.diskWidth; visible: win.diskWidth > 0 }
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }

                    ListView {
                        id: list
                        objectName: "list"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        focus: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: backend.processes

                        function reveal() { positionViewAtIndex(backend.selectedIndex(), ListView.Contain) }

                        HoverHandler { onHoveredChanged: backend.holdOrder = hovered }
                        ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }

                        delegate: Rectangle {
                            id: row
                            required property string rowId
                            required property string name
                            required property string icon
                            required property double cpu
                            required property double memory
                            required property double gpu
                            required property double disk
                            required property int processes
                            required property bool suspended
                            readonly property bool current: backend.selectedId === rowId

                            width: ListView.view.width
                            height: 30
                            color: current ? Qt.alpha(theme.accent, 0.2) : over.hovered ? Qt.alpha(theme.foreground, 0.05) : "transparent"

                            HoverHandler { id: over }
                            TapHandler { onTapped: { backend.selectedId = row.rowId; list.forceActiveFocus() } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 16
                                spacing: 12

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10
                                    AppIcon { icon: row.icon; name: row.name }
                                    Label {
                                        // Rounded up, or a fraction of a pixel cuts the name off.
                                        Layout.maximumWidth: Math.ceil(implicitWidth) + 1
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: row.name
                                        elide: Text.ElideRight
                                    }
                                    Label { visible: row.processes > 1; text: "×" + row.processes; opacity: 0.45 }
                                    Label {
                                        visible: row.suspended
                                        text: qsTr("suspended")
                                        font.pixelSize: 11
                                        color: theme.colors.yellow || theme.accent
                                    }
                                    Item { Layout.fillWidth: true }
                                }
                                RowLayout {
                                    Layout.preferredWidth: win.cpuWidth
                                    Layout.maximumWidth: win.cpuWidth
                                    spacing: 8
                                    Item { Layout.fillWidth: true }
                                    Rectangle {
                                        implicitWidth: 52
                                        implicitHeight: 6
                                        color: win.line
                                        Rectangle {
                                            anchors.left: parent.left
                                            height: parent.height
                                            width: parent.width * Math.min(1, row.cpu / 100)
                                            color: row.cpu > 50 ? (theme.colors.red || theme.accent) : theme.accent
                                        }
                                    }
                                    Label { Layout.preferredWidth: 52; horizontalAlignment: Text.AlignRight; text: fmt.percent(row.cpu) }
                                }
                                Label { Layout.preferredWidth: win.memoryWidth; horizontalAlignment: Text.AlignRight; text: fmt.bytes(row.memory) }
                                Label {
                                    Layout.preferredWidth: win.gpuWidth
                                    horizontalAlignment: Text.AlignRight
                                    text: fmt.number(row.gpu, 0) + "%"
                                    opacity: row.gpu > 0 ? 1 : 0.45
                                }
                                Label {
                                    Layout.preferredWidth: win.diskWidth
                                    visible: win.diskWidth > 0
                                    horizontalAlignment: Text.AlignRight
                                    text: row.disk < 0 ? "—" : fmt.rate(row.disk)
                                    opacity: row.disk > 104857 ? 1 : 0.45
                                }
                            }
                        }

                        Label {
                            anchors.centerIn: parent
                            visible: list.count === 0
                            text: search.text !== "" ? qsTr("Nothing matches") : qsTr("Reading processes…")
                            opacity: 0.5
                        }
                    }
                }

                Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: win.line; visible: win.wide }
                DetailPane {
                    objectName: "detail"
                    visible: win.wide
                    Layout.preferredWidth: 320
                    Layout.fillHeight: true
                    format: fmt
                    onAct: (action, pid) => win.act(action, pid)
                }
            }
        }
    }

    Dialog {
        id: confirm
        objectName: "confirm"
        property string action: "end"
        property var target: ({})
        readonly property string subject: target.name || ""

        anchors.centerIn: Overlay.overlay
        width: Math.min(440, win.width - 40)
        modal: true
        focus: true
        padding: 24
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection || win.line
            radius: theme.radius
        }
        function go() {
            backend.send(target, action)
            close()
        }

        contentItem: ColumnLayout {
            spacing: 14
            focus: true
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            Keys.onReturnPressed: confirm.go()
            Keys.onEnterPressed: confirm.go()

            Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                font.pixelSize: 17
                wrapMode: Text.Wrap
                text: confirm.action === "kill" ? qsTr("Force kill %1?").arg(confirm.subject)
                    : confirm.action === "suspend" ? qsTr("Suspend %1?").arg(confirm.subject)
                    : qsTr("End %1?").arg(confirm.subject)
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.7
                text: (confirm.action === "kill" ? qsTr("It stops at once and unsaved work is lost.")
                       : confirm.action === "suspend" ? qsTr("It freezes until you resume it.")
                       : qsTr("It is asked to quit. Unsaved work may be lost."))
                      + " " + qsTr("%Ln processes are affected.", "", confirm.target.count || 0)
            }
            Label {
                Layout.fillWidth: true
                visible: confirm.target.critical === true
                wrapMode: Text.Wrap
                color: theme.colors.red || theme.accent
                text: qsTr("Your desktop depends on this. You could lose your whole session.")
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: 8
                ActionButton { text: qsTr("Cancel"); keys: "Esc"; onClicked: confirm.close() }
                ActionButton {
                    danger: true
                    keys: "Enter"
                    text: confirm.action === "kill" ? qsTr("Force kill")
                        : confirm.action === "suspend" ? qsTr("Suspend") : qsTr("End")
                    onClicked: confirm.go()
                }
            }
        }
        onOpened: contentItem.forceActiveFocus()
        onClosed: list.forceActiveFocus()
    }

    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection || win.line
            radius: theme.radius
        }

        ColumnLayout {
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Repeater {
                model: [
                    { keys: "/", action: qsTr("Filter the list") },
                    { keys: "↑ ↓", action: qsTr("Select") },
                    { keys: "Del", action: qsTr("End (ask to quit)") },
                    { keys: "⇧ Del", action: qsTr("Force kill") },
                    { keys: "S", action: qsTr("Suspend or resume") },
                    { keys: "Space", action: qsTr("Pause updates") },
                    { keys: "Tab", action: qsTr("All, apps or background") },
                    { keys: "1 – 5", action: qsTr("Sort by CPU, memory, GPU, disk or name") },
                    { keys: "Esc", action: qsTr("Clear the filter") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 24
                    Label { Layout.preferredWidth: 64; text: modelData.keys; color: theme.accent; font.bold: true }
                    Label { text: modelData.action }
                }
            }
        }
    }
}
