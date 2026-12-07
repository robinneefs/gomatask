import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One part of the machine in detail.
Item {
    id: view
    required property var format
    property string part // "cpu", "memory", "gpu", "disk" or "network"
    signal closed()
    signal showApp(string key)

    readonly property var hardware: backend.hardware
    readonly property var stats: backend.stats
    readonly property var history: backend.history
    readonly property bool compact: backend.compact
    readonly property int gap: compact ? 8 : 12
    readonly property color blue: theme.colors.blue || theme.accent
    readonly property color magenta: theme.colors.magenta || theme.accent
    readonly property color green: theme.colors.green || theme.accent
    readonly property color yellow: theme.colors.yellow || theme.accent
    readonly property color cyan: theme.colors.cyan || theme.accent

    function past(key) { return (hardware.history && hardware.history[key]) || [] }
    function peak(values, floor) { return Math.max(floor, ...values) }

    // A name and its value on one line.
    component Fact: RowLayout {
        property string name
        property string value
        Layout.fillWidth: true
        Label { Layout.fillWidth: true; text: parent.name; opacity: 0.55; elide: Text.ElideRight }
        Label { textFormat: Text.PlainText; text: parent.value }
    }

    // A large graph with its latest value.
    component Chart: Panel {
        id: chart
        property var values: []
        property real maximum: 100
        property int plot: view.compact ? 70 : 110
        Layout.preferredWidth: 1
        Graph {
            Layout.fillWidth: true
            Layout.preferredHeight: chart.plot
            values: chart.values
            maximum: chart.maximum
            color: chart.tint
        }
    }

    // The apps using most of something; a click goes to one in the list.
    component Leaders: Panel {
        id: leaders
        property var apps: []
        property bool bytes: true
        Repeater {
            model: leaders.apps.length
            Item {
                id: leader
                required property int index
                readonly property var app: leaders.apps[index] || ({})
                Layout.fillWidth: true
                implicitHeight: view.compact ? 18 : 24

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: Math.min(4, theme.radius)
                    color: Qt.alpha(theme.foreground, over.containsMouse ? 0.07 : 0)
                }
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    AppIcon { implicitWidth: 14; implicitHeight: 14; icon: leader.app.icon || ""; name: leader.app.name || "" }
                    Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: leader.app.name || ""; elide: Text.ElideRight }
                    Label { text: view.format.bytes(leader.app.value || 0) }
                }
                MouseArea {
                    id: over
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.showApp(leader.app.key)
                }
            }
        }
        Label { visible: leaders.apps.length === 0; text: qsTr("Nothing to show"); opacity: 0.5 }
    }

    RowLayout {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: view.gap
        spacing: 12
        Label {
            objectName: "viewTitle"
            text: view.part === "cpu" ? "CPU" : view.part === "gpu" ? "GPU" : view.part === "memory" ? qsTr("Memory")
                : view.part === "disk" ? qsTr("Disk") : qsTr("Network")
            font.pixelSize: view.compact ? 15 : 19
            font.weight: Font.DemiBold
        }
        Label {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: view.part === "cpu" ? view.hardware.model || "" : view.part === "gpu" ? view.stats.gpuName || "" : ""
            opacity: 0.55
            elide: Text.ElideRight
        }
        ActionButton {
            implicitHeight: view.compact ? 24 : 30
            text: qsTr("Back to apps")
            keys: "Esc"
            onClicked: view.closed()
        }
    }

    Flickable {
        id: flick
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: view.gap
        contentHeight: page.height + view.gap
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ThinScrollBar {}

        Loader {
            id: page
            x: view.gap
            width: flick.width - view.gap * 2
            sourceComponent: view.part === "cpu" ? cpu : view.part === "memory" ? memory : view.part === "gpu" ? gpu
                : view.part === "disk" ? disk : view.part === "network" ? network : null
            onSourceComponentChanged: flick.contentY = 0
        }
    }

    Component {
        id: cpu
        ColumnLayout {
            id: processor
            spacing: view.gap
            readonly property var threads: view.hardware.threads || []
            readonly property bool hybrid: threads.some(t => t.efficiency)

            RowLayout {
                spacing: view.gap
                Chart {
                    title: qsTr("ALL THREADS")
                    note: view.format.percent(view.stats.cpu || 0)
                    tint: view.blue
                    values: view.history.cpu || []
                }
                Panel {
                    Layout.fillWidth: false
                    Layout.preferredWidth: 260
                    Layout.fillHeight: true
                    title: qsTr("NOW")
                    tint: view.blue
                    Fact { name: qsTr("Temperature"); value: view.stats.cpuTemperature >= 0 ? view.format.number(view.stats.cpuTemperature, 0) + " °C" : "—" }
                    Fact { name: qsTr("Fastest core"); value: view.stats.cpuGHz >= 0 ? view.format.number(view.stats.cpuGHz, 2) + " GHz" : "—" }
                    Fact { name: qsTr("Threads"); value: String(processor.threads.length) }
                    Fact { name: qsTr("Load average"); value: view.hardware.load || "—" }
                }
            }

            Repeater {
                model: processor.hybrid ? 2 : 1
                Panel {
                    id: set
                    required property int index
                    // Counts, not lists, so the little graphs aren't rebuilt
                    // with every reading.
                    readonly property int first: processor.hybrid && index === 1
                        ? processor.threads.findIndex(t => t.efficiency) : 0
                    readonly property int count: processor.threads.filter(t => !processor.hybrid || t.efficiency === (index === 1)).length
                    title: !processor.hybrid ? qsTr("EACH THREAD") : index === 0 ? qsTr("PERFORMANCE CORES") : qsTr("EFFICIENCY CORES")
                    tint: view.blue

                    GridLayout {
                        id: cells
                        Layout.fillWidth: true
                        columns: Math.max(2, Math.floor(width / (view.compact ? 110 : 140)))
                        columnSpacing: 6
                        rowSpacing: 6
                        uniformCellWidths: true

                        Repeater {
                            model: set.count
                            Rectangle {
                                id: cell
                                required property int index
                                readonly property var thread: processor.threads[set.first + index] || ({})
                                Layout.fillWidth: true
                                implicitHeight: view.compact ? 40 : 58
                                radius: Math.min(4, theme.radius)
                                color: Qt.alpha(view.blue, 0.06)
                                border.color: Qt.alpha(view.blue, 0.25)

                                Graph {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    values: view.past("thread " + cell.thread.index)
                                    color: view.blue
                                }
                                Label { x: 6; y: 3; text: cell.thread.index === undefined ? "" : cell.thread.index; font.pixelSize: 10; opacity: 0.55 }
                                Label {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 6
                                    y: 3
                                    text: view.format.number(cell.thread.usage, 0) + "%"
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: memory
        ColumnLayout {
            spacing: view.gap
            readonly property var info: view.hardware.memory || ({})
            readonly property real total: Math.max(1, info.total || 1)

            Panel {
                title: qsTr("WHERE IT IS")
                note: view.format.bytes(info.total)
                tint: view.magenta
                // In use, then cache that can be reclaimed, then untouched.
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: view.compact ? 14 : 22
                    radius: Math.min(4, theme.radius)
                    color: Qt.alpha(theme.foreground, 0.08)
                    Row {
                        anchors.fill: parent
                        Rectangle { height: parent.height; width: parent.width * (info.used || 0) / total; color: view.magenta }
                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.max(0, (info.available || 0) - (info.free || 0)) / total
                            color: Qt.alpha(view.magenta, 0.35)
                        }
                    }
                }
                Fact { name: qsTr("In use"); value: view.format.bytes(info.used) }
                Fact { name: qsTr("Free for apps"); value: view.format.bytes(info.available) }
                Fact { name: qsTr("Cache, given back when needed"); value: view.format.bytes(info.cached) }
                Fact { name: qsTr("Shared"); value: view.format.bytes(info.shared) }
                Fact {
                    name: qsTr("Swap")
                    value: info.swapTotal > 0 ? view.format.bytes(info.swapUsed) + " / " + view.format.bytes(info.swapTotal) : "—"
                }
            }
            RowLayout {
                spacing: view.gap
                Chart { title: qsTr("IN USE"); note: view.format.bytes(info.used); tint: view.magenta; values: view.history.memory || []; Layout.alignment: Qt.AlignTop }
                Leaders { title: qsTr("BIGGEST APPS"); tint: view.magenta; apps: view.hardware.topMemory || []; Layout.preferredWidth: 1; Layout.alignment: Qt.AlignTop }
            }
        }
    }

    Component {
        id: gpu
        ColumnLayout {
            spacing: view.gap
            Label { visible: !view.stats.hasGpu; text: qsTr("No NVIDIA readings"); opacity: 0.5 }

            GridLayout {
                visible: view.stats.hasGpu === true
                Layout.fillWidth: true
                columns: 2
                columnSpacing: view.gap
                rowSpacing: view.gap
                uniformCellWidths: true
                Chart { title: qsTr("USAGE"); note: view.format.number(view.stats.gpu, 0) + "%"; tint: view.green; values: view.history.gpu || [] }
                Chart {
                    title: qsTr("VIDEO MEMORY")
                    note: view.format.bytes(view.stats.vramUsed) + " / " + view.format.bytes(view.stats.vramTotal)
                    tint: view.green
                    values: view.past("vram")
                    maximum: view.stats.vramTotal || 100
                }
                Chart {
                    title: qsTr("POWER")
                    note: view.format.number(view.stats.gpuWatts, 0) + (view.stats.gpuWattsLimit > 0 ? " / " + view.format.number(view.stats.gpuWattsLimit, 0) : "") + " W"
                    tint: view.yellow
                    values: view.past("watts")
                    maximum: view.stats.gpuWattsLimit > 0 ? view.stats.gpuWattsLimit : view.peak(view.past("watts"), 100)
                }
                Chart { title: qsTr("TEMPERATURE"); note: view.format.number(view.stats.gpuTemperature, 0) + " °C"; tint: theme.colors.red || theme.accent; values: view.past("gpuTemperature") }
            }
            RowLayout {
                visible: view.stats.hasGpu === true
                spacing: view.gap
                Panel {
                    title: qsTr("NOW")
                    tint: view.green
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    // -1 where the driver doesn't say.
                    Fact { name: qsTr("Fan"); value: view.stats.gpuFan >= 0 ? view.format.number(view.stats.gpuFan, 0) + "%" : "—" }
                    Fact { name: qsTr("Core clock"); value: view.stats.gpuClock >= 0 ? view.format.number(view.stats.gpuClock, 0) + " MHz" : "—" }
                    Fact { name: qsTr("Memory clock"); value: view.stats.gpuMemoryClock >= 0 ? view.format.number(view.stats.gpuMemoryClock, 0) + " MHz" : "—" }
                    Fact { name: qsTr("Video encoder"); value: view.stats.gpuEncoder >= 0 ? view.format.number(view.stats.gpuEncoder, 0) + "%" : "—" }
                    Fact { name: qsTr("Video decoder"); value: view.stats.gpuDecoder >= 0 ? view.format.number(view.stats.gpuDecoder, 0) + "%" : "—" }
                }
                Leaders { title: qsTr("USING VIDEO MEMORY"); tint: view.green; apps: view.hardware.topVram || []; Layout.preferredWidth: 1; Layout.alignment: Qt.AlignTop }
            }
        }
    }

    Component {
        id: disk
        ColumnLayout {
            spacing: view.gap
            readonly property var disks: view.hardware.disks || []
            readonly property var volumes: view.hardware.volumes || []

            // Two side by side where there is room.
            GridLayout {
                Layout.fillWidth: true
                columns: view.width >= 900 && disks.length > 1 ? 2 : 1
                columnSpacing: view.gap
                rowSpacing: view.gap
                uniformCellWidths: true
                Repeater {
                    model: disks.length
                    Panel {
                        id: drive
                        required property int index
                        readonly property var info: disks[index] || ({})
                        title: (info.model || info.name || "").toUpperCase()
                        note: [info.name, view.format.bytes(info.size),
                               info.temperature >= 0 ? view.format.number(info.temperature, 0) + " °C" : ""].filter(s => s).join(" · ")
                        tint: view.yellow

                        RowLayout {
                            spacing: view.gap
                            Repeater {
                                model: 2
                                ColumnLayout {
                                    id: flow
                                    required property int index
                                    readonly property string key: (index === 0 ? "read " : "write ") + drive.info.name
                                    Layout.preferredWidth: 1
                                    Fact { name: flow.index === 0 ? qsTr("Read") : qsTr("Write"); value: view.format.rate(flow.index === 0 ? drive.info.read : drive.info.write) }
                                    Graph {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: view.compact ? 44 : 64
                                        values: view.past(flow.key)
                                        maximum: view.peak(view.past(flow.key), 5242880)
                                        color: view.yellow
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Panel {
                title: qsTr("SPACE")
                tint: view.yellow
                Repeater {
                    model: volumes.length
                    ColumnLayout {
                        id: volume
                        required property int index
                        readonly property var info: volumes[index] || ({})
                        readonly property real share: info.total > 0 ? info.used / info.total : 0
                        spacing: 4
                        Fact {
                            name: (volume.info.path || "") + "  ·  " + (volume.info.type || "")
                            value: view.format.bytes(volume.info.used) + " / " + view.format.bytes(volume.info.total)
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 6
                            radius: 3
                            color: Qt.alpha(theme.foreground, 0.08)
                            Rectangle {
                                width: parent.width * volume.share
                                height: parent.height
                                radius: 3
                                color: volume.share > 0.9 ? (theme.colors.red || theme.accent) : view.yellow
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: network
        ColumnLayout {
            spacing: view.gap
            readonly property var networks: view.hardware.networks || []

            Repeater {
                model: networks.length
                Panel {
                    id: link
                    required property int index
                    readonly property var info: networks[index] || ({})
                    title: (info.name || "").toUpperCase()
                    note: info.connected ? [info.address, info.speed > 0 ? info.speed + " Mb/s" : ""].filter(s => s).join(" · ")
                                         : qsTr("Not connected")
                    tint: view.cyan

                    RowLayout {
                        // A link that is down has nothing to plot.
                        visible: link.info.connected === true
                        spacing: view.gap
                        Repeater {
                            model: 2
                            ColumnLayout {
                                id: way
                                required property int index
                                readonly property string key: (index === 0 ? "down " : "up ") + link.info.name
                                Layout.preferredWidth: 1
                                Fact { name: way.index === 0 ? qsTr("Download") : qsTr("Upload"); value: view.format.rate(way.index === 0 ? link.info.down : link.info.up) }
                                Graph {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: view.compact ? 44 : 64
                                    values: view.past(way.key)
                                    maximum: view.peak(view.past(way.key), 1048576)
                                    color: view.cyan
                                }
                                Fact { name: qsTr("Since start-up"); value: view.format.bytes(way.index === 0 ? link.info.received : link.info.sent) }
                            }
                        }
                    }
                }
            }
        }
    }
}
