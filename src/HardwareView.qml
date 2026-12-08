import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One part of the machine in detail.
Item {
    id: view
    required property var format
    property string part // "cpu", "memory", "gpu", "disk" or "network"
    signal showApp(string key)

    readonly property var hardware: backend.hardware
    readonly property var stats: backend.stats
    readonly property var history: backend.history
    readonly property bool compact: backend.compact
    readonly property int gap: backend.pad
    // Too narrow for two things side by side: everything goes below each other.
    readonly property bool narrow: width < 700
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
        property color mark: "transparent" // ties the line to a part of a bar
        Layout.fillWidth: true
        spacing: 8
        Rectangle { visible: parent.mark.a > 0; implicitWidth: 7; implicitHeight: 7; radius: 2; color: parent.mark }
        Label { Layout.fillWidth: true; text: parent.name; opacity: 0.55; elide: Text.ElideRight }
        Value { text: parent.value }
    }

    // A large graph with its latest value.
    component Chart: Panel {
        id: chart
        property var values: []
        property string unit: "percent"
        property real limit: 0
        property real total: 0
        property string key
        property int least: view.compact ? 80 : 110
        Layout.preferredWidth: 1
        Layout.fillHeight: true
        fill: true
        big: true
        Plot {
            Layout.fillWidth: true
            Layout.fillHeight: true
            format: view.format
            values: chart.values
            unit: chart.unit
            limit: chart.limit
            total: chart.total
            key: chart.key
            least: chart.least
            color: chart.tint
        }
    }

    // The apps using most of something; a click goes to one in the list.
    component Leaders: Panel {
        id: leaders
        property var apps: []
        property bool bytes: true
        readonly property real most: Math.max(1, ...apps.map(app => app.value || 0))
        Repeater {
            model: leaders.apps.length
            Item {
                id: leader
                required property int index
                readonly property var app: leaders.apps[index] || ({})
                Layout.fillWidth: true
                implicitHeight: view.compact ? 22 : 28

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: -6
                    anchors.rightMargin: -6
                    radius: Math.min(4, theme.radius)
                    color: Qt.alpha(theme.foreground, over.containsMouse ? 0.07 : 0)
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.bottomMargin: 3
                    spacing: 8
                    AppIcon { implicitWidth: 14; implicitHeight: 14; icon: leader.app.icon || ""; name: leader.app.name || "" }
                    Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: leader.app.name || ""; elide: Text.ElideRight }
                    // Above the row's own click, so the figure copies.
                    Value { z: 1; text: view.format.bytes(leader.app.value || 0) }
                }
                // Its size against the biggest one.
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 2
                    radius: 1
                    color: Qt.alpha(theme.foreground, 0.07)
                    Rectangle {
                        anchors.left: parent.left
                        height: parent.height
                        radius: 1
                        width: parent.width * (leader.app.value || 0) / leaders.most
                        color: Qt.alpha(leaders.tint, 0.8)
                        Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                    }
                }
                MouseArea {
                    id: over
                    anchors.fill: parent
                    z: -1
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.showApp(leader.app.key)
                }
            }
        }
        Label { visible: leaders.apps.length === 0; text: qsTr("Nothing to show"); opacity: 0.5 }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: page.height + view.gap * 2
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ThinScrollBar {}

        Loader {
            id: page
            x: view.gap
            y: view.gap
            width: flick.width - view.gap * 2
            // At least the whole window, so the graphs use the room there is.
            height: item ? Math.max(item.implicitHeight, flick.height - view.gap * 2) : 0
            sourceComponent: view.part === "cpu" ? cpu : view.part === "memory" ? memory : view.part === "gpu" ? gpu
                : view.part === "disk" ? disk : view.part === "network" ? network : null
            onSourceComponentChanged: { flick.contentY = 0; appear.restart() }
        }
        NumberAnimation { id: appear; target: page; property: "opacity"; from: 0; to: 1; duration: 180; easing.type: Easing.OutCubic }
    }

    Component {
        id: cpu
        ColumnLayout {
            id: processor
            spacing: view.gap
            readonly property var threads: view.hardware.threads || []
            readonly property bool hybrid: threads.some(t => t.efficiency)

            GridLayout {
                columns: view.narrow ? 1 : 2
                columnSpacing: view.gap
                rowSpacing: view.gap
                Chart {
                    title: qsTr("ALL THREADS")
                    note: view.format.percent(view.stats.cpu || 0)
                    tint: view.blue
                    values: view.history.cpu || []
                    key: "cpu"
                }
                Panel {
                    Layout.fillWidth: view.narrow
                    Layout.preferredWidth: view.narrow ? -1 : 280
                    Layout.fillHeight: !view.narrow
                    title: qsTr("NOW")
                    tint: view.blue
                    words: true
                    Fact { name: qsTr("Temperature"); value: view.stats.cpuTemperature >= 0 ? view.format.number(view.stats.cpuTemperature, 0) + " °C" : "—" }
                    Fact { name: qsTr("Fastest core"); value: view.stats.cpuGHz >= 0 ? view.format.number(view.stats.cpuGHz, 2) + " GHz" : "—" }
                    Fact { name: qsTr("Threads"); value: String(processor.threads.length) }
                    Fact { name: qsTr("Load average"); value: view.hardware.load || "—" }
                    // Laptops only.
                    Fact {
                        visible: view.stats.battery !== undefined
                        name: qsTr("Battery")
                        value: view.format.number(view.stats.battery, 0) + "% · " + (view.stats.batteryStatus || "")
                    }
                    Fact {
                        visible: view.stats.batteryWatts > 0
                        name: view.stats.batteryStatus === "Charging" ? qsTr("Charging at") : qsTr("Drawing")
                        value: view.format.number(view.stats.batteryWatts, 1) + " W"
                    }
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
                    fill: true
                    Layout.fillHeight: true
                    note: qsTr("each 0–100%")
                    title: !processor.hybrid ? qsTr("EACH THREAD") : index === 0 ? qsTr("PERFORMANCE CORES") : qsTr("EFFICIENCY CORES")
                    tint: view.blue

                    GridLayout {
                        id: cells
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        // Rows of equal length, so no core is left on its own.
                        readonly property int fit: Math.max(2, Math.floor(width / (view.compact ? 110 : 140)))
                        columns: {
                            // The widest layout that divides evenly, if it isn't too tall.
                            for (let n = fit; n >= Math.max(2, fit / 2); --n)
                                if (set.count % n === 0) return n
                            return Math.max(1, Math.ceil(set.count / Math.max(1, Math.ceil(set.count / fit))))
                        }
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
                                Layout.fillHeight: true
                                implicitHeight: view.compact ? 44 : 58
                                radius: Math.min(4, theme.radius)
                                // Busier cores are brighter.
                                readonly property real heat: Math.min(1, (thread.usage || 0) / 100)
                                color: Qt.alpha(view.blue, 0.05 + heat * 0.35)
                                border.color: Qt.alpha(view.blue, 0.22 + heat * 0.6)
                                Behavior on color { ColorAnimation { duration: 300 } }

                                // Too small for lines: every cell runs from 0 to 100%.
                                Graph {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    values: view.past("thread " + cell.thread.index)
                                    slots: backend.span
                                    color: view.blue
                                    guides: false
                                }
                                Label { x: 6; y: 3; text: cell.thread.index === undefined ? "" : cell.thread.index; font.pixelSize: 10; opacity: 0.55 }
                                Value {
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
                words: true
                title: qsTr("WHERE IT IS")
                note: view.format.bytes(info.total)
                big: true
                tint: view.magenta
                // In use, then cache that can be reclaimed, then untouched.
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: view.compact ? 16 : 22
                    radius: Math.min(4, theme.radius)
                    color: Qt.alpha(theme.foreground, 0.08)
                    Layout.bottomMargin: 2
                    Row {
                        anchors.fill: parent
                        Rectangle {
                            height: parent.height
                            width: parent.width * (info.used || 0) / total
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Qt.darker(view.magenta, 1.35) }
                                GradientStop { position: 1; color: view.magenta }
                            }
                        }
                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.max(0, (info.available || 0) - (info.free || 0)) / total
                            color: Qt.alpha(view.magenta, 0.35)
                        }
                    }
                }
                Fact { name: qsTr("In use"); value: view.format.bytes(info.used); mark: view.magenta }
                Fact { name: qsTr("Free for apps"); value: view.format.bytes(info.available); mark: Qt.alpha(theme.foreground, 0.2) }
                Fact { name: qsTr("Cache, given back when needed"); value: view.format.bytes(info.cached); mark: Qt.alpha(view.magenta, 0.45) }
                Fact { name: qsTr("Shared"); value: view.format.bytes(info.shared) }
                Fact {
                    name: qsTr("Swap")
                    value: info.swapTotal > 0 ? view.format.bytes(info.swapUsed) + " / " + view.format.bytes(info.swapTotal) : "—"
                }
            }
            GridLayout {
                columns: view.narrow ? 1 : 2
                columnSpacing: view.gap
                rowSpacing: view.gap
                uniformCellWidths: true
                Chart { title: qsTr("IN USE"); note: view.format.bytes(info.used); tint: view.magenta; values: view.history.memory || []; total: info.total || 0; key: "memory" }
                Leaders { title: qsTr("BIGGEST APPS"); tint: view.magenta; apps: view.hardware.topMemory || []; Layout.preferredWidth: 1; Layout.fillHeight: true }
            }
        }
    }

    Component {
        id: gpu
        ColumnLayout {
            spacing: view.gap
            Label { visible: !view.stats.hasGpu; text: qsTr("No graphics readings"); opacity: 0.5 }
            Item { visible: !view.stats.hasGpu; Layout.fillHeight: true }

            GridLayout {
                visible: view.stats.hasGpu === true
                Layout.fillWidth: true
                columns: view.narrow ? 1 : 2
                columnSpacing: view.gap
                rowSpacing: view.gap
                uniformCellWidths: true
                Chart { title: qsTr("USAGE"); note: view.format.number(view.stats.gpu, 0) + "%"; tint: view.green; values: view.history.gpu || []; key: "gpu" }
                Chart {
                    visible: view.stats.vramTotal > 0
                    title: qsTr("VIDEO MEMORY")
                    note: view.format.bytes(view.stats.vramUsed) + " / " + view.format.bytes(view.stats.vramTotal)
                    tint: view.green
                    values: view.past("vram")
                    unit: "bytes"
                    limit: view.stats.vramTotal || 0
                    key: "vram"
                }
                Chart {
                    visible: view.stats.gpuWatts >= 0
                    title: qsTr("POWER")
                    note: view.format.number(view.stats.gpuWatts, 0) + (view.stats.gpuWattsLimit > 0 ? " / " + view.format.number(view.stats.gpuWattsLimit, 0) : "") + " W"
                    tint: view.yellow
                    values: view.past("watts")
                    unit: "watts"
                    limit: view.stats.gpuWattsLimit > 0 ? view.stats.gpuWattsLimit : 300
                    key: "watts"
                }
                Chart { visible: view.stats.gpuTemperature >= 0; title: qsTr("TEMPERATURE"); note: view.format.number(view.stats.gpuTemperature, 0) + " °C"; tint: theme.colors.red || theme.accent; values: view.past("gpuTemperature"); unit: "temperature"; key: "gpuTemperature" }
            }
            GridLayout {
                visible: view.stats.hasGpu === true
                Layout.fillHeight: false
                columns: view.narrow ? 1 : 2
                columnSpacing: view.gap
                rowSpacing: view.gap
                uniformCellWidths: true
                Panel {
                    title: qsTr("NOW")
                    tint: view.green
                    words: true
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    // -1 where the driver doesn't say.
                    Fact { name: qsTr("Fan"); value: view.stats.gpuFan >= 0 ? view.format.number(view.stats.gpuFan, 0) + "%" : "—" }
                    Fact { name: qsTr("Core clock"); value: view.stats.gpuClock >= 0 ? view.format.number(view.stats.gpuClock, 0) + " MHz" : "—" }
                    Fact { name: qsTr("Memory clock"); value: view.stats.gpuMemoryClock >= 0 ? view.format.number(view.stats.gpuMemoryClock, 0) + " MHz" : "—" }
                    Fact { name: qsTr("Video encoder"); value: view.stats.gpuEncoder >= 0 ? view.format.number(view.stats.gpuEncoder, 0) + "%" : "—" }
                    Fact { name: qsTr("Video decoder"); value: view.stats.gpuDecoder >= 0 ? view.format.number(view.stats.gpuDecoder, 0) + "%" : "—" }
                }
                Leaders { title: qsTr("USING VIDEO MEMORY"); tint: view.green; apps: view.hardware.topVram || []; Layout.preferredWidth: 1; Layout.fillHeight: true }
            }
        }
    }

    Component {
        id: disk
        ColumnLayout {
            spacing: view.gap
            readonly property var disks: view.hardware.disks || []
            readonly property var volumes: view.hardware.volumes || []

            // Two side by side where each still has room for reading beside writing.
            GridLayout {
                id: drives
                Layout.fillWidth: true
                columns: view.width >= 1100 && disks.length > 1 ? 2 : 1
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
                        fill: true
                        Layout.fillHeight: true
                        // An odd one out takes the whole row.
                        Layout.columnSpan: drives.columns === 2 && index === disks.length - 1 && disks.length % 2 ? 2 : 1

                        GridLayout {
                            Layout.fillHeight: true
                            columns: drive.width >= 500 ? 2 : 1
                            columnSpacing: view.gap
                            rowSpacing: view.gap
                            uniformCellWidths: true
                            Repeater {
                                model: 2
                                ColumnLayout {
                                    id: flow
                                    required property int index
                                    readonly property string key: (index === 0 ? "read " : "write ") + drive.info.name
                                    Layout.preferredWidth: 1
                                    Layout.fillHeight: true
                                    Fact { name: flow.index === 0 ? qsTr("Read") : qsTr("Write"); value: view.format.rate(flow.index === 0 ? drive.info.read : drive.info.write) }
                                    Plot {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        format: view.format
                                        least: view.compact ? 40 : 70
                                        unit: "rate"
                                        key: flow.key
                                        values: view.past(flow.key)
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
                        Layout.topMargin: index > 0 ? 4 : 0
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
                                id: used
                                readonly property color ink: volume.share > 0.9 ? (theme.colors.red || theme.accent) : view.yellow
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: Qt.darker(used.ink, 1.4) }
                                    GradientStop { position: 1; color: used.ink }
                                }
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
                    words: true
                    fill: info.connected === true
                    Layout.fillHeight: info.connected === true

                    GridLayout {
                        // A link that is down has nothing to plot.
                        visible: link.info.connected === true
                        Layout.fillHeight: true
                        columns: link.width >= 500 ? 2 : 1
                        columnSpacing: view.gap
                        rowSpacing: view.gap
                        uniformCellWidths: true
                        Repeater {
                            model: 2
                            ColumnLayout {
                                id: way
                                required property int index
                                readonly property string key: (index === 0 ? "down " : "up ") + link.info.name
                                Layout.preferredWidth: 1
                                Layout.fillHeight: true
                                Fact { name: way.index === 0 ? qsTr("Download") : qsTr("Upload"); value: view.format.rate(way.index === 0 ? link.info.down : link.info.up) }
                                Plot {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    format: view.format
                                    least: view.compact ? 60 : 80
                                    unit: "rate"
                                    key: way.key
                                    values: view.past(way.key)
                                    color: view.cyan
                                }
                                Fact { name: qsTr("Since start-up"); value: view.format.bytes(way.index === 0 ? link.info.received : link.info.sent) }
                            }
                        }
                    }
                }
            }
            // With no link up, nothing else stretches.
            Item { visible: !networks.some(n => n.connected); Layout.fillHeight: true }
        }
    }
}
