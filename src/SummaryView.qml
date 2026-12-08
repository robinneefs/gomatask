import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A bit of everything at once. Each card opens its own tab.
Item {
    id: view
    required property var format
    signal showApp(string key)
    signal open(string name)

    readonly property var hardware: backend.hardware
    readonly property var stats: backend.stats
    readonly property var history: backend.history
    readonly property int gap: backend.pad
    readonly property bool broad: width >= 1000
    readonly property bool narrow: width < 700
    readonly property color blue: theme.colors.blue || theme.accent
    readonly property color magenta: theme.colors.magenta || theme.accent
    readonly property color green: theme.colors.green || theme.accent
    readonly property color yellow: theme.colors.yellow || theme.accent
    readonly property color cyan: theme.colors.cyan || theme.accent
    readonly property color red: theme.colors.red || theme.accent
    readonly property var memory: hardware.memory || ({})
    readonly property var threads: hardware.threads || []
    property string by: "cpu" // the top apps' measure

    // Every device's series of one kind added together, newest last.
    function total(prefix) {
        const all = hardware.history || ({})
        const sum = []
        for (const key in all) {
            if (key.indexOf(prefix) !== 0) continue
            const list = all[key]
            while (sum.length < list.length) sum.unshift(0)
            for (let i = 0; i < list.length; ++i) sum[sum.length - list.length + i] += list[i]
        }
        return sum
    }

    // A name, a meter and a value on one line.
    component Meter: RowLayout {
        id: line
        property string name
        property string value
        property real share
        property color color
        property bool heat: false
        property int nameWidth: 64
        spacing: 8
        Label { Layout.preferredWidth: line.nameWidth; textFormat: Text.PlainText; text: line.name; opacity: 0.55; elide: Text.ElideRight }
        BlockMeter { Layout.fillWidth: true; share: line.share; color: line.color; heat: line.heat }
        Value { Layout.preferredWidth: 58; horizontalAlignment: Text.AlignRight; text: line.value }
    }

    // A coloured word with its reading, above the mirrored graphs.
    component Rate: RowLayout {
        property string name
        property real bytes
        property color color
        spacing: 6
        Label { text: parent.name; color: parent.color }
        Value { text: view.format.rate(parent.bytes) }
    }

    Flickable {
        id: flick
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
            height: Math.max(implicitHeight, flick.height - view.gap * 2)
            spacing: view.gap

            Panel {
                title: "CPU"
                note: view.format.percent(view.stats.cpu || 0)
                big: true
                tint: view.blue
                fill: true
                link: true
                onOpened: view.open("cpu")
                Layout.fillHeight: true

                GridLayout {
                    Layout.fillHeight: true
                    columns: view.narrow ? 1 : 2
                    columnSpacing: view.gap
                    rowSpacing: view.gap

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        DotGraph {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredHeight: 100
                            values: view.history.cpu || []
                            color: view.blue
                            heat: true
                        }
                        Label {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            opacity: 0.55
                            text: [view.stats.cpuTemperature >= 0 ? view.format.number(view.stats.cpuTemperature, 0) + " °C" : "",
                                   view.stats.cpuGHz >= 0 ? view.format.number(view.stats.cpuGHz, 2) + " GHz" : "",
                                   view.hardware.load || "", view.hardware.model || ""].filter(s => s).join("  ·  ")
                        }
                    }
                    // Every thread, read down each column.
                    GridLayout {
                        id: cores
                        readonly property int across: view.narrow ? Math.max(1, Math.min(4, Math.floor((view.width - view.gap * 3) / (106 + view.gap))))
                            : view.width >= 1150 ? 4 : view.width >= 850 ? 3 : 2
                        Layout.alignment: view.narrow ? Qt.AlignHCenter : Qt.AlignVCenter
                        Layout.fillWidth: false
                        flow: GridLayout.TopToBottom
                        rows: Math.max(1, Math.ceil(view.threads.length / across))
                        columnSpacing: view.gap
                        rowSpacing: 3
                        Repeater {
                            model: view.threads.length
                            RowLayout {
                                id: core
                                required property int index
                                readonly property var thread: view.threads[index] || ({})
                                spacing: 4
                                Label { Layout.preferredWidth: 18; text: core.index; font.pixelSize: 10; opacity: 0.45 }
                                BlockMeter {
                                    Layout.preferredWidth: 46
                                    implicitHeight: 7
                                    share: (core.thread.usage || 0) / 100
                                    color: view.blue
                                    heat: true
                                }
                                Value {
                                    Layout.preferredWidth: 30
                                    horizontalAlignment: Text.AlignRight
                                    font.pixelSize: 10
                                    text: view.format.number(core.thread.usage, 0) + "%"
                                }
                            }
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                columns: view.broad ? 3 : 1
                columnSpacing: view.gap
                rowSpacing: view.gap
                uniformCellWidths: true

                Panel {
                    title: qsTr("MEMORY")
                    note: view.format.bytes(view.memory.used) + " / " + view.format.bytes(view.memory.total)
                    tint: view.magenta
                    link: true
                    words: true
                    onOpened: view.open("memory")
                    Layout.fillHeight: true
                    Repeater {
                        model: [
                            { name: qsTr("In use"), value: view.memory.used, of: view.memory.total, color: view.magenta },
                            { name: qsTr("Available"), value: view.memory.available, of: view.memory.total, color: view.green },
                            { name: qsTr("Cache"), value: view.memory.cached, of: view.memory.total, color: view.cyan },
                            { name: qsTr("Swap"), value: view.memory.swapUsed, of: view.memory.swapTotal, color: view.yellow }
                        ]
                        Meter {
                            required property var modelData
                            Layout.fillHeight: true
                            nameWidth: 72
                            name: modelData.name
                            value: view.format.bytes(modelData.value)
                            share: modelData.of > 0 ? modelData.value / modelData.of : 0
                            color: modelData.color
                        }
                    }
                }

                Panel {
                    title: "GPU"
                    note: view.stats.hasGpu && view.stats.gpuFan >= 0 ? qsTr("Fan %1%").arg(view.format.number(view.stats.gpuFan, 0)) : ""
                    tint: view.green
                    link: true
                    onOpened: view.open("gpu")
                    Layout.fillHeight: true
                    Label { visible: !view.stats.hasGpu; text: qsTr("No graphics readings"); opacity: 0.5 }
                    GridLayout {
                        id: dials
                        visible: view.stats.hasGpu === true
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        columns: 4
                        uniformCellWidths: true
                        readonly property int size: Math.max(52, Math.min(78, (width - columnSpacing * 3) / 4))
                        Gauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            size: dials.size
                            color: view.green
                            label: qsTr("Usage")
                            share: (view.stats.gpu || 0) / 100
                            reading: view.stats.gpu >= 0 ? view.format.number(view.stats.gpu, 0) + "%" : "—"
                        }
                        Gauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            size: dials.size
                            color: view.cyan
                            label: "VRAM"
                            share: view.stats.vramTotal > 0 ? view.stats.vramUsed / view.stats.vramTotal : 0
                            reading: view.stats.vramTotal > 0 ? view.format.number(view.stats.vramUsed / 1073741824, 1) + "G" : "—"
                        }
                        Gauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            size: dials.size
                            color: view.yellow
                            label: qsTr("Power")
                            share: view.stats.gpuWattsLimit > 0 ? view.stats.gpuWatts / view.stats.gpuWattsLimit : 0
                            reading: view.stats.gpuWatts >= 0 ? view.format.number(view.stats.gpuWatts, 0) + "W" : "—"
                        }
                        Gauge {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            size: dials.size
                            color: view.red
                            label: qsTr("Heat")
                            share: (view.stats.gpuTemperature || 0) / 100
                            reading: view.stats.gpuTemperature >= 0 ? view.format.number(view.stats.gpuTemperature, 0) + "°" : "—"
                        }
                    }
                }

                Panel {
                    id: space
                    // The fullest first, as many as the other cards have lines.
                    readonly property var volumes: (view.hardware.volumes || []).slice()
                        .sort((a, b) => b.used / Math.max(1, b.total) - a.used / Math.max(1, a.total))
                    title: qsTr("SPACE")
                    tint: view.yellow
                    link: true
                    words: true
                    onOpened: view.open("disk")
                    Layout.fillHeight: true
                    Repeater {
                        model: Math.min(4, space.volumes.length)
                        Meter {
                            required property int index
                            readonly property var info: space.volumes[index] || ({})
                            Layout.fillHeight: true
                            nameWidth: view.width >= 1500 ? 170 : 112
                            name: info.path === "/" ? "/" : String(info.path || "").split("/").pop()
                            value: view.format.number(100 * share, 0) + "%"
                            share: info.total > 0 ? info.used / info.total : 0
                            color: share > 0.9 ? view.red : view.yellow
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: view.broad ? 3 : 1
                columnSpacing: view.gap
                rowSpacing: view.gap
                uniformCellWidths: true

                Panel {
                    readonly property var down: view.total("down ")
                    readonly property var up: view.total("up ")
                    title: qsTr("NETWORK")
                    tint: view.cyan
                    fill: true
                    link: true
                    onOpened: view.open("network")
                    Layout.fillHeight: true
                    Rate { name: "↓ " + qsTr("Download"); bytes: view.stats.netDown || 0; color: view.cyan }
                    DotGraph {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: 90
                        values: parent.parent.down
                        below: parent.parent.up
                        maximum: Math.max(1048576, ...parent.parent.down, ...parent.parent.up)
                        color: view.cyan
                        belowColor: view.magenta
                    }
                    Rate { name: "↑ " + qsTr("Upload"); bytes: view.stats.netUp || 0; color: view.magenta }
                }

                Panel {
                    id: drives
                    readonly property var read: view.total("read ")
                    readonly property var written: view.total("write ")
                    title: qsTr("DISK")
                    tint: view.yellow
                    fill: true
                    link: true
                    onOpened: view.open("disk")
                    Layout.fillHeight: true
                    Rate { name: "↓ " + qsTr("Read"); bytes: view.stats.diskRead || 0; color: view.yellow }
                    DotGraph {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: 90
                        values: drives.read
                        below: drives.written
                        maximum: Math.max(5242880, ...drives.read, ...drives.written)
                        color: view.yellow
                        belowColor: view.red
                    }
                    Rate { name: "↑ " + qsTr("Write"); bytes: view.stats.diskWrite || 0; color: view.red }
                }

                Panel {
                    id: leading
                    readonly property var apps: (view.by === "cpu" ? view.hardware.topCpu : view.hardware.topMemory) || []
                    readonly property real most: Math.max(view.by === "cpu" ? 5 : 1, ...apps.map(app => app.value || 0))
                    readonly property color ink: view.by === "cpu" ? view.blue : view.magenta
                    title: qsTr("TOP APPS")
                    tint: ink
                    fill: true
                    Layout.fillHeight: true

                    RowLayout {
                        Layout.fillHeight: false
                        spacing: 4
                        Repeater {
                            model: [{ key: "cpu", label: "CPU" }, { key: "memory", label: qsTr("Memory") }]
                            ActionButton {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 22
                                centered: true
                                small: true
                                text: modelData.label
                                checked: view.by === modelData.key
                                onClicked: view.by = modelData.key
                            }
                        }
                    }
                    // As many as there is room for.
                    ColumnLayout {
                        id: rows
                        Layout.fillHeight: true
                        Layout.preferredHeight: 100
                        spacing: 0
                        clip: true
                        Repeater {
                            model: Math.max(0, Math.min(leading.apps.length, Math.floor(rows.height / 20)))
                            Item {
                                id: app
                                required property int index
                                readonly property var info: leading.apps[index] || ({})
                                Layout.fillWidth: true
                                implicitHeight: 20
                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 8
                                    AppIcon { implicitWidth: 13; implicitHeight: 13; icon: app.info.icon || ""; name: app.info.name || "" }
                                    Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: app.info.name || ""; elide: Text.ElideRight }
                                    BlockMeter { Layout.preferredWidth: 58; implicitHeight: 7; share: (app.info.value || 0) / leading.most; color: leading.ink }
                                    Value {
                                        z: 1
                                        Layout.preferredWidth: 52
                                        horizontalAlignment: Text.AlignRight
                                        text: view.by === "cpu" ? view.format.percent(app.info.value || 0) : view.format.bytes(app.info.value || 0)
                                    }
                                }
                                MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.PointingHandCursor; onClicked: view.showApp(app.info.key) }
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
            }
        }
    }
}
