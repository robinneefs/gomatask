import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1280
    height: 820
    minimumWidth: 360
    minimumHeight: 480
    visible: true
    title: "GomaTask"
    color: theme.background
    font.family: "monospace"
    font.pixelSize: compact ? 11 : 13

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color line: Qt.alpha(theme.foreground, 0.09)
    // The darker strip behind the tabs and the status line.
    readonly property color band: theme.colors.darker_background || Qt.darker(theme.background, theme.light ? 1.08 : 1.35)
    readonly property bool compact: backend.compact
    // The open tab: "" for the processes, or the part of the machine.
    property string view: backend.tab
    onViewChanged: {
        drawer = false
        backend.tab = view
        search.text = view === "services" ? serviceFilter : backend.filter
    }
    readonly property bool listing: view === ""
    // These read on their own timers, so pausing the readings changes nothing there.
    readonly property bool pausable: ["history", "startup", "services", "specs"].indexOf(view) < 0 || backend.paused
    readonly property var tabs: ["overview", "", "cpu", "memory", "gpu", "disk", "network", "history", "startup", "services", "specs"]
    readonly property bool hardwareShown: ["cpu", "memory", "gpu", "disk", "network"].indexOf(view) >= 0
    property string serviceFilter: ""
    function titleOf(name) {
        return name === "overview" ? qsTr("Overview") : name === "cpu" ? "CPU" : name === "gpu" ? "GPU" : name === "memory" ? qsTr("Memory")
            : name === "disk" ? qsTr("Disk") : name === "network" ? qsTr("Network")
            : name === "history" ? qsTr("History") : name === "startup" ? qsTr("Startup apps")
            : name === "services" ? qsTr("Services") : name === "specs" ? qsTr("Hardware") : ""
    }
    function openView(name) {
        view = name
        // Typing or Delete must not reach a list that is out of sight.
        list.forceActiveFocus()
    }
    function step(by) { openView(tabs[(tabs.indexOf(view) + by + tabs.length) % tabs.length]) }

    readonly property bool wide: width >= 1000
    // As the window narrows: the tabs take more rows, then the toolbar does.
    readonly property bool stacked: width < 860
    readonly property bool phone: width < 700
    // Where the tall cards would not fit, they are the short strips.
    readonly property bool brief: compact || stacked || height < 650 || width < 1100
    // In a narrow window the details slide out over the list when asked for.
    property bool drawer: false
    onWideChanged: drawer = false
    readonly property bool typing: search.activeFocus
    readonly property bool asking: confirm.visible || settings.visible || rowMenu.visible || question.visible
        || runner.visible || lookup.visible
    readonly property var stats: backend.stats
    readonly property var history: backend.history

    // Sizes shared by the heading and the rows. A column of width 0 is hidden;
    // compact adds the classic ones as room allows.
    readonly property int listWidth: width - (wide ? detailWidth : 0)
    readonly property int detailWidth: compact ? 270 : 320
    readonly property int rowHeight: compact ? 22 : 36
    readonly property int controlHeight: compact ? 26 : 36
    readonly property int gap: compact ? 8 : 12
    readonly property int inset: backend.pad
    readonly property int pidWidth: compact && listWidth >= 640 ? 58 : 0
    readonly property int userWidth: compact && listWidth >= 900 ? 66 : 0
    readonly property int threadsWidth: compact && listWidth >= 780 ? 56 : 0
    readonly property bool bars: listWidth >= (compact ? 540 : 680) // the little CPU meters
    readonly property int cpuWidth: !bars ? (compact ? 48 : 62) : compact ? 92 : 150
    readonly property int memoryWidth: compact ? 66 : 90
    readonly property int vramWidth: compact && listWidth >= 720 ? 62 : 0
    readonly property int gpuWidth: listWidth < (compact ? 460 : 560) ? 0 : compact ? 40 : 60
    readonly property int diskWidth: listWidth >= (compact ? 560 : 700) ? (compact ? 74 : 100) : 0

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
        // For the cards: no decimal once there are three figures before it.
        function speed(value) { return number(value / 1048576, value < 104857600 ? 1 : 0) }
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
        if (!listing || info.id === undefined || info.self || asking) return
        // The highlight stays on what is being asked about.
        backend.selectedId = info.id
        carryOut(action, backend.target(pid))
    }

    function carryOut(action, target) {
        if (target.count === undefined) return
        if (action === "resume" || (action === "suspend" && !target.critical && target.own)) {
            backend.send(target, action)
            return
        }
        confirm.action = action
        confirm.target = target
        confirm.open()
    }

    // For a right click, or the Menu key on the selected row.
    function openMenu(item) {
        // A menu already open moves to the new row; a dialog keeps its place.
        if (confirm.visible || settings.visible || question.visible || runner.visible || lookup.visible) return
        if (rowMenu.visible) rowMenu.close()
        if (!rowMenu.openFor()) return
        if (item) {
            rowMenu.popup()
        } else {
            list.reveal()
            const row = list.itemAtIndex(backend.selectedIndex())
            rowMenu.popup(row || list, 40, row ? row.height : 0)
        }
    }

    Shortcut { sequence: "?"; enabled: !win.typing && !win.asking; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing && !win.asking; onActivated: Qt.quit() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "/"; enabled: !win.typing && !win.asking; onActivated: { if (win.view !== "services") win.view = ""; search.forceActiveFocus() } }
    Shortcut { sequence: "Ctrl+F"; enabled: !win.asking; onActivated: { if (win.view !== "services") win.view = ""; search.forceActiveFocus() } }
    Shortcut {
        sequence: "Escape"
        enabled: !win.asking && !help.visible
        onActivated: {
            if (win.drawer) { win.drawer = false; return }
            if (win.listing || (win.view === "services" && search.text !== "")) search.text = ""; else win.view = ""
            list.forceActiveFocus()
        }
    }
    Shortcut { sequence: "Return"; enabled: !win.typing && !win.asking && win.listing && !win.wide; onActivated: win.drawer = !win.drawer }
    Shortcut { sequence: "Down"; enabled: !win.asking && win.listing; onActivated: { backend.selectOffset(1); list.reveal() } }
    Shortcut { sequence: "Up"; enabled: !win.asking && win.listing; onActivated: { backend.selectOffset(-1); list.reveal() } }
    Shortcut { sequence: "S"; enabled: !win.typing && !win.asking && win.listing; onActivated: win.act(backend.selected.suspended ? "resume" : "suspend", 0) }
    Shortcut { sequence: "Delete"; enabled: !win.typing && !win.asking && win.listing; onActivated: win.act("end", 0) }
    Shortcut { sequence: "Shift+Delete"; enabled: !win.typing && !win.asking && win.listing; onActivated: win.act("kill", 0) }
    Shortcut { sequence: "Tab"; enabled: !win.asking && win.listing; onActivated: backend.view = backend.view === "all" ? "apps" : backend.view === "apps" ? "background" : "all" }
    Shortcut { sequence: "1"; enabled: !win.typing && win.listing; onActivated: backend.sortBy("cpu") }
    Shortcut { sequence: "2"; enabled: !win.typing && win.listing; onActivated: backend.sortBy("memory") }
    Shortcut { sequence: "3"; enabled: !win.typing && win.listing; onActivated: backend.sortBy("gpu") }
    Shortcut { sequence: "4"; enabled: !win.typing && win.listing; onActivated: backend.sortBy("disk") }
    Shortcut { sequence: "5"; enabled: !win.typing && win.listing; onActivated: backend.sortBy("name") }
    Shortcut { sequence: "Ctrl+0"; enabled: !win.asking; onActivated: win.openView("overview") }
    Shortcut { sequence: "Ctrl+1"; enabled: !win.asking; onActivated: win.openView("") }
    Shortcut { sequence: "Ctrl+2"; enabled: !win.asking; onActivated: win.openView("cpu") }
    Shortcut { sequence: "Ctrl+3"; enabled: !win.asking; onActivated: win.openView("memory") }
    Shortcut { sequence: "Ctrl+4"; enabled: !win.asking; onActivated: win.openView("gpu") }
    Shortcut { sequence: "Ctrl+5"; enabled: !win.asking; onActivated: win.openView("disk") }
    Shortcut { sequence: "Ctrl+6"; enabled: !win.asking; onActivated: win.openView("network") }
    Shortcut { sequence: "Ctrl+7"; enabled: !win.asking; onActivated: win.openView("history") }
    Shortcut { sequence: "Ctrl+8"; enabled: !win.asking; onActivated: win.openView("startup") }
    Shortcut { sequence: "Ctrl+9"; enabled: !win.asking; onActivated: win.openView("services") }
    Shortcut { sequence: "Ctrl+PgDown"; enabled: !win.asking; onActivated: win.step(1) }
    Shortcut { sequence: "Ctrl+PgUp"; enabled: !win.asking; onActivated: win.step(-1) }
    Shortcut { sequence: "Menu"; enabled: !win.asking && win.listing; onActivated: win.openMenu(null) }
    Shortcut { sequence: "Shift+F10"; enabled: !win.asking && win.listing; onActivated: win.openMenu(null) }
    Shortcut { sequence: "Ctrl+R"; enabled: !win.asking; onActivated: runner.open() }
    Shortcut { sequence: "Ctrl+L"; enabled: !win.asking; onActivated: lookup.open() }
    Shortcut { sequence: "Ctrl+,"; enabled: !win.asking; onActivated: settings.open() }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.asking; onActivated: win.openView("specs") }

    component Heading: Label {
        property string key
        property string title
        text: title + (backend.sortKey === key ? (backend.descending ? " ↓" : " ↑") : "")
        color: backend.sortKey === key ? theme.accent : theme.foreground
        opacity: backend.sortKey === key ? 1 : 0.6
        font.pixelSize: win.compact ? 10 : 11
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

            // The tabs: the processes, then the machine part by part.
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: strip.implicitHeight + backend.pad * 2
                color: win.band

                GridLayout {
                    id: strip
                    x: backend.pad
                    y: backend.pad
                    width: parent.width - backend.pad * 2
                    readonly property int gap: win.stacked ? 8 : backend.pad
                    columns: !win.stacked ? 9 : win.width < 660 ? 3 : 6
                    columnSpacing: gap
                    rowSpacing: gap
                    uniformCellWidths: win.stacked

                    // The overview, under the app's own icon.
                    Rectangle {
                        id: home
                        objectName: "tab-overview"
                        readonly property bool current: win.view === "overview"
                        visible: !win.stacked
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: win.brief ? 56 : 132
                        radius: Math.min(8, theme.radius)
                        color: current ? Qt.tint(theme.background, Qt.alpha(theme.accent, 0.2)) : theme.background
                        border.color: current ? Qt.alpha(theme.accent, 0.75) : Qt.alpha(theme.foreground, homeHover.hovered ? 0.22 : 0.07)
                        Accessible.role: Accessible.PageTab
                        Accessible.name: qsTr("Overview")
                        HoverHandler { id: homeHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: win.openView("overview") }
                        Image {
                            anchors.centerIn: parent
                            width: Math.min(36, home.width - 8)
                            height: width
                            source: "qrc:/gomatask-symbolic.svg"
                            // Drawn at twice the size, so it stays sharp on a scaled screen.
                            sourceSize: Qt.size(width * 2, height * 2)
                            opacity: home.current || homeHover.hovered ? 1 : 0.75
                        }
                        Rectangle {
                            visible: home.current
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 3
                            color: theme.accent
                        }
                    }
                    Tile {
                        compact: win.brief
                        objectName: "tab-processes"
                        title: qsTr("PROCESSES")
                        tint: theme.accent
                        current: win.listing
                        onClicked: win.openView("")
                        graph: false
                        value: fmt.number(win.stats.processes, 0)
                        detail: qsTr("%Ln open apps", "", win.stats.windows || 0)
                        note: win.stats.busiest ? qsTr("Busiest: %1").arg(win.stats.busiest) : ""
                    }
                    Tile {
                        compact: win.brief
                        title: "CPU"
                        objectName: "tab-cpu"
                        current: win.view === "cpu"
                        onClicked: win.openView("cpu")
                        tint: theme.colors.blue || theme.accent
                        value: fmt.number(win.stats.cpu, 0)
                        unit: "%"
                        detail: [win.stats.cpuTemperature >= 0 ? fmt.number(win.stats.cpuTemperature, 0) + " °C" : "",
                                 win.stats.cpuGHz >= 0 ? fmt.number(win.stats.cpuGHz, 1) + " GHz" : ""].filter(s => s).join(" · ")
                        values: win.history.cpu || []
                    }
                    Tile {
                        compact: win.brief
                        title: qsTr("MEMORY")
                        objectName: "tab-memory"
                        current: win.view === "memory"
                        onClicked: win.openView("memory")
                        tint: theme.colors.magenta || theme.accent
                        value: fmt.number(win.stats.memoryTotal ? 100 * win.stats.memoryUsed / win.stats.memoryTotal : 0, 0)
                        unit: "%"
                        detail: fmt.number((win.stats.memoryUsed || 0) / 1073741824, 1) + " / " + fmt.bytes(win.stats.memoryTotal)
                        values: win.history.memory || []
                    }
                    Tile {
                        compact: win.brief
                        title: "GPU"
                        objectName: "tab-gpu"
                        current: win.view === "gpu"
                        onClicked: win.openView("gpu")
                        tint: theme.colors.green || theme.accent
                        value: win.stats.hasGpu ? fmt.number(win.stats.gpu, 0) : "—"
                        unit: win.stats.hasGpu ? "%" : ""
                        detail: !win.stats.hasGpu ? qsTr("No graphics readings")
                            : [win.stats.gpuTemperature >= 0 ? fmt.number(win.stats.gpuTemperature, 0) + " °C" : "",
                               win.stats.vramTotal > 0 ? fmt.bytes(win.stats.vramUsed) : ""].filter(s => s).join(" · ")
                        values: win.history.gpu || []
                    }
                    Tile {
                        compact: win.brief
                        title: qsTr("DISK")
                        objectName: "tab-disk"
                        current: win.view === "disk"
                        onClicked: win.openView("disk")
                        unit: "MB/s"
                        tint: theme.colors.yellow || theme.accent
                        value: fmt.speed((win.stats.diskRead || 0) + (win.stats.diskWrite || 0))
                        detail: qsTr("%1% full").arg(fmt.number(win.stats.diskFull, 0))
                        values: win.history.disk || []
                        maximum: Math.max(5242880, ...(win.history.disk || []))
                    }
                    Tile {
                        compact: win.brief
                        title: qsTr("NETWORK")
                        objectName: "tab-network"
                        current: win.view === "network"
                        onClicked: win.openView("network")
                        unit: "MB/s"
                        tint: theme.colors.cyan || theme.accent
                        value: fmt.speed(win.stats.netDown || 0)
                        detail: qsTr("down · %1 up").arg(fmt.number((win.stats.netUp || 0) / 1048576, 1))
                        values: win.history.network || []
                        maximum: Math.max(1048576, ...(win.history.network || []))
                    }
                    Rectangle {
                        visible: !win.stacked
                        implicitWidth: 1
                        implicitHeight: win.brief ? 56 : 132
                        color: win.line
                    }
                    // The other tabs: a column beside the cards, or a row under them.
                    GridLayout {
                        Layout.columnSpan: win.stacked ? strip.columns : 1
                        Layout.fillWidth: win.stacked
                        Layout.preferredWidth: win.stacked ? -1 : win.brief ? 100 : 128
                        Layout.maximumWidth: win.stacked ? Number.POSITIVE_INFINITY : win.brief ? 100 : 128
                        // As tall as a card; left to itself it takes the window.
                        Layout.fillHeight: false
                        Layout.preferredHeight: win.stacked ? 24 : win.brief ? 56 : 132
                        Layout.maximumHeight: Layout.preferredHeight
                        columns: win.stacked ? 4 : 1
                        columnSpacing: 4
                        rowSpacing: 4
                        uniformCellWidths: true
                        Repeater {
                            model: [
                                // Beside the cards, the app's icon is the way to the overview.
                                { key: "overview", label: qsTr("Overview") },
                                { key: "history", label: qsTr("History") },
                                { key: "startup", label: qsTr("Startup") },
                                { key: "services", label: qsTr("Services") }
                            ]
                            ActionButton {
                                required property var modelData
                                objectName: modelData.key === "overview" ? "button-overview" : "tab-" + modelData.key
                                visible: modelData.key !== "overview" || win.stacked
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                implicitWidth: 1
                                implicitHeight: win.brief ? 16 : 30
                                small: win.brief
                                centered: true
                                text: modelData.label
                                checked: win.view === modelData.key
                                onClicked: win.openView(modelData.key)
                            }
                        }
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }

            // What belongs to the open tab, with pause where it applies, and settings.
            GridLayout {
                id: toolbar
                Layout.fillWidth: true
                Layout.topMargin: backend.pad
                Layout.leftMargin: backend.pad
                Layout.rightMargin: backend.pad
                Layout.bottomMargin: backend.pad
                columnSpacing: 8
                rowSpacing: 8
                readonly property bool two: win.phone && win.listing

                // A hardware tab says what it is looking at.
                Label {
                    objectName: "viewTitle"
                    Layout.row: 0
                    Layout.column: 0
                    visible: !win.listing
                    Layout.preferredHeight: win.controlHeight
                    verticalAlignment: Text.AlignVCenter
                    text: win.titleOf(win.view)
                    font.pixelSize: win.compact ? 15 : 19
                    font.weight: Font.DemiBold
                }
                Label {
                    visible: !win.listing && win.view !== "services"
                    Layout.row: 0
                    Layout.column: 1
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    // Left out where there is no room to read it.
                    text: win.width < 520 ? "" : win.view === "cpu" ? backend.hardware.model || "" : win.view === "gpu" ? win.stats.gpuName || ""
                        : win.view === "overview" ? qsTr("up %1").arg(fmt.duration(win.stats.uptime)) : ""
                    opacity: 0.55
                    elide: Text.ElideRight
                }

                Rectangle {
                    visible: win.listing || win.view === "services"
                    // The services' filter has a line of its own where the buttons leave no room.
                    Layout.row: win.phone && win.view === "services" ? 1 : 0
                    Layout.column: win.phone && win.view === "services" ? 0 : 2
                    Layout.columnSpan: win.phone && win.view === "services" ? 5 : 1
                    Layout.fillWidth: true
                    implicitHeight: win.controlHeight
                    radius: Math.min(5, theme.radius)
                    color: theme.colors.darker_background || Qt.darker(theme.background, 1.3)
                    border.color: search.activeFocus ? theme.accent : win.line

                    Label {
                        id: glass
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uf002"
                        color: search.activeFocus ? theme.accent : theme.foreground
                        opacity: search.activeFocus ? 1 : 0.45
                    }
                    TextInput {
                        id: search
                        objectName: "search"
                        anchors.fill: parent
                        anchors.leftMargin: 36
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.foreground
                        selectionColor: theme.accent
                        selectedTextColor: theme.accentForeground
                        clip: true
                        onTextChanged: {
                            if (win.view === "services") win.serviceFilter = text
                            else if (win.listing) backend.filter = text
                        }
                        Connections {
                            target: backend
                            function onViewChanged() { if (win.listing && search.text !== backend.filter) search.text = backend.filter }
                        }
                        onAccepted: list.forceActiveFocus()
                    }
                    Label {
                        anchors.fill: search
                        verticalAlignment: Text.AlignVCenter
                        visible: search.text === ""
                        text: win.view === "services" ? qsTr("Filter services") : qsTr("Filter by name, PID or command")
                        elide: Text.ElideRight
                        opacity: 0.45
                    }
                }
                Row {
                    visible: win.listing
                    Layout.row: toolbar.two ? 1 : 0
                    Layout.column: toolbar.two ? 2 : 3
                    Layout.columnSpan: toolbar.two ? 3 : 1
                    spacing: 2
                    Repeater {
                        model: [
                            { key: "all", label: qsTr("All") },
                            { key: "apps", label: qsTr("Apps") },
                            { key: "background", label: qsTr("Background") }
                        ]
                        delegate: ActionButton {
                            required property var modelData
                            implicitHeight: win.controlHeight
                            text: modelData.label
                            checked: backend.view === modelData.key
                            onClicked: backend.view = modelData.key
                        }
                    }
                }
                RowLayout {
                    Layout.row: 0
                    Layout.column: 4
                    Layout.alignment: Qt.AlignRight
                    spacing: 8
                    ActionButton {
                        objectName: "pauseButton"
                        visible: win.pausable
                        // Narrow, only its symbol.
                        readonly property bool symbol: win.width < 600
                        // The same width paused or not, so its neighbours stay put.
                        implicitWidth: symbol ? win.controlHeight : win.compact ? 92 : 112
                        implicitHeight: win.controlHeight
                        text: symbol ? (backend.paused ? "\uf04b" : "\uf04c") : backend.paused ? "\uf04b  " + qsTr("Paused") : "\uf04c  " + qsTr("Pause")
                        centered: true
                        tip: symbol ? qsTr("Pause") : ""
                        checked: backend.paused
                        onClicked: backend.paused = !backend.paused
                    }
                    ActionButton {
                        objectName: "specsButton"
                    implicitWidth: win.controlHeight
                    implicitHeight: win.controlHeight
                    text: "\uf2db"
                    tip: qsTr("Every part of this computer") + "  Ctrl H"
                    centered: true
                    checked: win.view === "specs"
                    onClicked: win.openView("specs")
                }
                ActionButton {
                    objectName: "findButton"
                        implicitWidth: win.controlHeight
                        implicitHeight: win.controlHeight
                        text: "\uf1e6"
                        tip: qsTr("What is using a port or file?") + "  Ctrl L"
                        centered: true
                        onClicked: lookup.open()
                    }
                    ActionButton {
                        objectName: "runButton"
                        implicitWidth: win.controlHeight
                        implicitHeight: win.controlHeight
                        text: "\uf120"
                        tip: qsTr("Run a command") + "  Ctrl R"
                        centered: true
                        onClicked: runner.open()
                    }
                    ActionButton {
                        objectName: "settingsButton"
                        implicitWidth: win.controlHeight
                        implicitHeight: win.controlHeight
                        text: "\uf013"
                        centered: true
                        onClicked: settings.open()
                    }
                }
            }

            WarningBanner {
                objectName: "banner"
                Layout.fillWidth: true
                Layout.leftMargin: backend.pad
                Layout.rightMargin: backend.pad
                Layout.bottomMargin: backend.pad
                format: fmt
                onShow: key => { win.view = ""; backend.reveal(key); list.reveal() }
                onEnd: key => {
                    win.view = ""
                    backend.reveal(key)
                    list.reveal()
                    if (backend.selectedId === key) win.act("end", 0)
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }

            HardwareView {
                objectName: "hardware"
                visible: win.hardwareShown
                Layout.fillWidth: true
                Layout.fillHeight: true
                format: fmt
                part: win.hardwareShown ? win.view : ""
                onShowApp: key => { win.view = ""; backend.reveal(key); list.forceActiveFocus() }
            }

            // Built only while it is shown: it draws the most.
            Loader {
                objectName: "overview"
                visible: win.view === "overview"
                active: visible
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: SummaryView {
                    format: fmt
                    onOpen: name => win.openView(name)
                    onShowApp: key => { win.view = ""; backend.reveal(key); list.forceActiveFocus() }
                }
            }

            HistoryView {
                objectName: "history"
                visible: win.view === "history"
                Layout.fillWidth: true
                Layout.fillHeight: true
                format: fmt
            }
            StartupView {
                objectName: "startup"
                visible: win.view === "startup"
                Layout.fillWidth: true
                Layout.fillHeight: true
                format: fmt
                onAsk: (title, detail, accept) => question.ask(title, detail, accept)
            }
            SpecsView {
                objectName: "specs"
                visible: win.view === "specs"
                Layout.fillWidth: true
                Layout.fillHeight: true
                format: fmt
            }
            ServicesView {
                objectName: "services"
                visible: win.view === "services"
                Layout.fillWidth: true
                Layout.fillHeight: true
                format: fmt
                filter: win.serviceFilter
                onAsk: (title, detail, accept) => question.ask(title, detail, accept)
            }

            Item {
                visible: win.listing
                Layout.fillWidth: true
                Layout.fillHeight: true

            RowLayout {
                anchors.fill: parent
                spacing: 0

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: win.inset
                        Layout.rightMargin: win.inset
                        Layout.preferredHeight: win.compact ? 22 : 32
                        Layout.maximumHeight: win.compact ? 22 : 32
                        spacing: win.gap

                        Heading { key: "name"; title: qsTr("Name"); Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft }
                        Heading { key: "pid"; title: "PID"; Layout.preferredWidth: win.pidWidth; visible: win.pidWidth > 0 }
                        Heading { key: "user"; title: qsTr("User"); Layout.preferredWidth: win.userWidth; visible: win.userWidth > 0 }
                        Heading { key: "threads"; title: qsTr("Threads"); Layout.preferredWidth: win.threadsWidth; visible: win.threadsWidth > 0 }
                        Heading { key: "cpu"; title: "CPU"; Layout.preferredWidth: win.cpuWidth }
                        Heading { key: "memory"; title: qsTr("Memory"); Layout.preferredWidth: win.memoryWidth }
                        Heading { key: "vram"; title: "VRAM"; Layout.preferredWidth: win.vramWidth; visible: win.vramWidth > 0 }
                        Heading { key: "gpu"; title: "GPU"; Layout.preferredWidth: win.gpuWidth; visible: win.gpuWidth > 0 }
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
                        topMargin: win.compact ? 0 : 4
                        bottomMargin: win.compact ? 0 : 4
                        // Rows glide to their new place when the order changes.
                        move: Transition { NumberAnimation { property: "y"; duration: 180; easing.type: Easing.OutCubic } }
                        moveDisplaced: move

                        function reveal() { positionViewAtIndex(backend.selectedIndex(), ListView.Contain) }

                        HoverHandler { id: listHover }
                        Connections {
                            target: backend
                            // Once the rows are in place.
                            function onRevealed() { Qt.callLater(list.reveal) }
                        }
                        Binding { target: backend; property: "holdOrder"; value: listHover.hovered || rowMenu.visible }
                        ScrollBar.vertical: ThinScrollBar {}

                        delegate: Item {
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
                            required property int index
                            required property int pid
                            required property string user
                            required property int threads
                            required property double vram
                            readonly property bool current: backend.selectedId === rowId
                            readonly property color hot: row.cpu > 50 ? (theme.colors.red || theme.accent) : theme.accent

                            width: ListView.view.width
                            height: win.rowHeight

                            HoverHandler { id: over }
                            TapHandler {
                                onTapped: {
                                    // A second click on the same app puts the panel away.
                                    const same = win.drawer && backend.selectedId === row.rowId
                                    backend.selectedId = row.rowId
                                    list.forceActiveFocus()
                                    if (!win.wide) win.drawer = !same
                                }
                            }
                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                onTapped: {
                                    backend.selectedId = row.rowId
                                    list.forceActiveFocus()
                                    win.openMenu(row)
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                // Compact rows run edge to edge and are striped.
                                anchors.leftMargin: win.compact ? 0 : 6
                                anchors.rightMargin: win.compact ? 0 : 6
                                anchors.topMargin: win.compact ? 0 : 1
                                anchors.bottomMargin: win.compact ? 0 : 1
                                radius: win.compact ? 0 : Math.min(5, theme.radius)
                                color: row.current ? Qt.alpha(theme.accent, win.compact ? 0.22 : 0.14)
                                     : over.hovered ? Qt.alpha(theme.foreground, 0.07)
                                     : win.compact && row.index % 2 ? Qt.alpha(theme.foreground, 0.025) : "transparent"
                                Rectangle {
                                    anchors.left: parent.left
                                    width: 3
                                    height: parent.height
                                    visible: row.current
                                    color: theme.accent
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: win.inset
                                anchors.rightMargin: win.inset
                                spacing: win.gap

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: win.compact ? 7 : 11
                                    AppIcon {
                                        implicitWidth: win.compact ? 14 : 20
                                        implicitHeight: implicitWidth
                                        icon: row.icon
                                        name: row.name
                                    }
                                    Label {
                                        // Rounded up, or a fraction of a pixel cuts the name off.
                                        Layout.maximumWidth: Math.ceil(implicitWidth) + 1
                                        Layout.fillWidth: true
                                        textFormat: Text.PlainText
                                        text: row.name
                                        elide: Text.ElideRight
                                    }
                                    Label { visible: row.processes > 1; text: row.processes; font.pixelSize: win.compact ? 10 : 11; opacity: 0.4 }
                                    Label {
                                        visible: row.suspended
                                        text: qsTr("suspended")
                                        font.pixelSize: 11
                                        color: theme.colors.yellow || theme.accent
                                    }
                                    Item { Layout.fillWidth: true }
                                }
                                Label {
                                    Layout.preferredWidth: win.pidWidth
                                    visible: win.pidWidth > 0
                                    horizontalAlignment: Text.AlignRight
                                    text: row.pid
                                    opacity: 0.6
                                }
                                Label {
                                    Layout.preferredWidth: win.userWidth
                                    visible: win.userWidth > 0
                                    horizontalAlignment: Text.AlignRight
                                    textFormat: Text.PlainText
                                    text: row.user
                                    elide: Text.ElideRight
                                    opacity: 0.6
                                }
                                Label {
                                    Layout.preferredWidth: win.threadsWidth
                                    visible: win.threadsWidth > 0
                                    horizontalAlignment: Text.AlignRight
                                    text: row.threads
                                    opacity: 0.6
                                }
                                RowLayout {
                                    Layout.preferredWidth: win.cpuWidth
                                    Layout.maximumWidth: win.cpuWidth
                                    spacing: win.compact ? 6 : 10
                                    Item { Layout.fillWidth: true }
                                    Rectangle {
                                        visible: win.bars
                                        implicitWidth: win.compact ? 40 : 64
                                        implicitHeight: 4
                                        radius: 2
                                        color: Qt.alpha(theme.foreground, 0.07)
                                        Rectangle {
                                            anchors.left: parent.left
                                            height: parent.height
                                            radius: 2
                                            // Anything above nothing shows at least a dot.
                                            width: row.cpu < 0.05 ? 0 : Math.max(4, parent.width * Math.min(1, row.cpu / 100))
                                            color: row.hot
                                            Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                    Label {
                                        Layout.preferredWidth: win.compact ? 40 : 52
                                        horizontalAlignment: Text.AlignRight
                                        text: fmt.percent(row.cpu)
                                        color: row.cpu > 50 ? row.hot : theme.foreground
                                        opacity: row.cpu < 0.05 ? 0.3 : 1
                                    }
                                }
                                Label { Layout.preferredWidth: win.memoryWidth; horizontalAlignment: Text.AlignRight; text: fmt.bytes(row.memory) }
                                Label {
                                    Layout.preferredWidth: win.vramWidth
                                    visible: win.vramWidth > 0
                                    horizontalAlignment: Text.AlignRight
                                    text: row.vram > 0 ? fmt.bytes(row.vram) : "·"
                                    opacity: row.vram > 0 ? 1 : 0.25
                                }
                                Label {
                                    Layout.preferredWidth: win.gpuWidth
                                    visible: win.gpuWidth > 0
                                    horizontalAlignment: Text.AlignRight
                                    text: row.gpu >= 0.5 ? fmt.number(row.gpu, 0) + "%" : "·"
                                    opacity: row.gpu >= 0.5 ? 1 : 0.25
                                }
                                Label {
                                    Layout.preferredWidth: win.diskWidth
                                    visible: win.diskWidth > 0
                                    horizontalAlignment: Text.AlignRight
                                    text: row.disk >= 52429 ? fmt.rate(row.disk) : row.disk < 0 ? "—" : "·"
                                    opacity: row.disk >= 52429 ? 1 : 0.25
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
                    Layout.preferredWidth: win.detailWidth
                    Layout.fillHeight: true
                    format: fmt
                    onAct: (action, pid) => win.act(action, pid)
                }
            }

                Item {
                    id: slide
                    objectName: "drawer"
                    readonly property real out: win.drawer && !win.wide ? 1 : 0
                    property real shown: out
                    Behavior on shown { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    visible: shown > 0
                    // With too little list left to be worth showing, it takes all of it.
                    width: win.width < 560 ? parent.width : Math.min(win.detailWidth + 30, parent.width - 120)
                    height: parent.height
                    x: win.rightToLeft ? (shown - 1) * width : parent.width - shown * width
                    clip: false

                    // A shadow onto the list it covers.
                    Rectangle {
                        x: win.rightToLeft ? parent.width : -width
                        width: 24
                        height: parent.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: win.rightToLeft ? 1 : 0; color: "transparent" }
                            GradientStop { position: win.rightToLeft ? 0 : 1; color: Qt.rgba(0, 0, 0, theme.light ? 0.14 : 0.35) }
                        }
                    }
                    Rectangle { x: win.rightToLeft ? parent.width - 1 : 0; width: 1; height: parent.height; z: 1; color: Qt.alpha(theme.accent, 0.5) }
                    // Clicks on the panel stay on the panel.
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: wheel => wheel.accepted = true }
                    Loader {
                        anchors.fill: parent
                        active: slide.visible
                        sourceComponent: DetailPane {
                            format: fmt
                            closable: true
                            onClosed: { win.drawer = false; list.forceActiveFocus() }
                            onAct: (action, pid) => win.act(action, pid)
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: win.compact ? 26 : 32
                Layout.maximumHeight: win.compact ? 26 : 32
                color: win.band

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: backend.pad
                anchors.rightMargin: backend.pad
                spacing: 18

                Label {
                    Layout.fillWidth: true
                    text: qsTr("%Ln items", "", backend.processes.count) + "  ·  " + qsTr("up %1").arg(fmt.duration(win.stats.uptime))
                    font.pixelSize: win.compact ? 10 : 11
                    opacity: 0.45
                    elide: Text.ElideRight
                }
                Repeater {
                    model: [
                        { keys: "/", action: qsTr("Filter"), list: true },
                        { keys: "↑↓", action: qsTr("Select"), list: true },
                        { keys: "Del", action: qsTr("End"), list: true },
                        { keys: "Ctrl 0–9", action: qsTr("Tabs"), list: false },
                        { keys: "?", action: qsTr("Shortcuts"), list: false }
                    ]
                    delegate: Row {
                        required property var modelData
                        visible: win.width >= 860 && (win.listing || !modelData.list)
                        spacing: 6
                        Label { text: modelData.keys; font.pixelSize: 11; color: theme.accent }
                        Label { text: modelData.action; font.pixelSize: 11; opacity: 0.5 }
                    }
                }
            }
            }
        }
    }

    // A word that the click copied something.
    Rectangle {
        id: toast
        objectName: "toast"
        property string text
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 44
        z: 100
        visible: opacity > 0
        opacity: 0
        width: Math.min(said.implicitWidth + 28, parent.width - 40)
        height: 30
        radius: Math.min(6, theme.radius)
        color: theme.colors.darker_background || theme.background
        border.color: Qt.alpha(theme.accent, 0.5)
        Label {
            id: said
            anchors.centerIn: parent
            width: Math.min(implicitWidth, toast.width - 20)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: qsTr("Copied %1").arg(toast.text)
        }
        Behavior on opacity { NumberAnimation { duration: 150 } }
        Timer { id: fade; interval: 1400; onTriggered: toast.opacity = 0 }
        Connections {
            target: backend
            function onCopied(text) { toast.text = text; toast.opacity = 1; fade.restart() }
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
        topPadding: 24
        bottomPadding: 24
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.25 : 0.55) }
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
                visible: confirm.target.own === false
                wrapMode: Text.Wrap
                opacity: 0.7
                text: qsTr("It belongs to another user, so your password is asked for next.")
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
                    solid: true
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

    Question {
        id: question
        objectName: "question"
        anchors.centerIn: Overlay.overlay
        width: Math.min(440, win.width - 40)
        onClosed: list.forceActiveFocus()
    }

    // An open menu keeps clicks from the list, so this catches them: a right
    // click on another app moves the menu there, anything else closes it.
    MouseArea {
        parent: Overlay.overlay
        anchors.fill: parent
        z: -1
        visible: rowMenu.visible
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            rowMenu.close()
            if (mouse.button !== Qt.RightButton || !win.listing) return
            const at = mapToItem(list, mouse.x, mouse.y)
            if (at.x < 0 || at.y < 0 || at.x > list.width || at.y > list.height) return
            const row = list.itemAt(at.x + list.contentX, at.y + list.contentY)
            if (!row) return
            backend.selectedId = row.rowId
            win.openMenu(row)
        }
    }

    RowMenu {
        id: rowMenu
        objectName: "rowMenu"
        onAct: (action, target) => Qt.callLater(win.carryOut, action, target)
        onClosed: list.forceActiveFocus()
    }

    RunDialog {
        id: runner
        objectName: "runner"
        anchors.centerIn: Overlay.overlay
        width: Math.min(440, win.width - 40)
        onClosed: list.forceActiveFocus()
    }

    FindDialog {
        id: lookup
        objectName: "lookup"
        anchors.centerIn: Overlay.overlay
        width: Math.min(520, win.width - 40)
        onShowApp: key => { win.view = ""; backend.reveal(key); list.reveal() }
        onClosed: list.forceActiveFocus()
    }

    SettingsDialog {
        id: settings
        objectName: "settings"
        anchors.centerIn: Overlay.overlay
        width: Math.min(420, win.width - 40)
        height: Math.min(implicitHeight, win.height - 24)
        onClosed: list.forceActiveFocus()
    }

    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        width: Math.min(520, win.width - 24)
        modal: true
        focus: true
        padding: 24
        topPadding: 24
        bottomPadding: 24
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.25 : 0.55) }
        background: Rectangle {
            color: theme.background
            border.color: theme.colors.selection || win.line
            radius: theme.radius
        }

        ColumnLayout {
            width: help.availableWidth
            spacing: win.phone ? 4 : 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Repeater {
                model: [
                    { keys: "/", action: qsTr("Filter the list") },
                    { keys: "↑ ↓", action: qsTr("Select") },
                    { keys: "Del", action: qsTr("End (ask to quit)") },
                    { keys: "⇧ Del", action: qsTr("Force kill") },
                    { keys: "S", action: qsTr("Suspend or resume") },
                    { keys: "Menu", action: qsTr("Actions for the selected app (or right click)") },
                    { keys: "Tab", action: qsTr("All, apps or background") },
                    { keys: "1 – 5", action: qsTr("Sort by CPU, memory, GPU, disk or name") },
                    { keys: "Ctrl 0–9", action: qsTr("Switch tabs") },
                    { keys: "Enter", action: qsTr("Show or hide details in a narrow window") },
                    { keys: "Esc", action: qsTr("Back to processes, or clear the filter") },
                    { keys: "Ctrl R", action: qsTr("Run a command") },
                    { keys: "Ctrl L", action: qsTr("What is using a port or file?") },
                    { keys: "Ctrl H", action: qsTr("Hardware details") },
                    { keys: "Ctrl ,", action: qsTr("Settings") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: win.phone ? 12 : 24
                    Label { Layout.preferredWidth: 76; text: modelData.keys; color: theme.accent; font.bold: true }
                    Label { Layout.fillWidth: true; text: modelData.action; wrapMode: Text.Wrap }
                }
            }
        }
    }
}
