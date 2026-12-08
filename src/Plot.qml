import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A graph that says what it shows: labelled lines, a scale that can be
// changed, the reading under the pointer, and the low, average and peak.
ColumnLayout {
    id: plot
    required property var format
    property var values: []
    property color color: "white"
    property string unit: "percent" // "percent", "rate", "bytes", "watts" or "temperature"
    property real limit: 0          // the most there can be, where there is such a thing
    property real total: 0          // what 100% stands for, in bytes
    property string key             // under which the chosen scale is remembered
    property bool details: true     // the line under the graph
    property int least: 60          // the least height of the graph itself

    // 0: follows the readings.
    property real ceiling: key === "" ? (unit === "rate" ? 0 : full) : backend.chartScale(key, unit === "rate" ? 0 : full)
    readonly property int slots: backend.span
    readonly property var shown: (values || []).slice(-slots)
    readonly property real full: unit === "percent" || unit === "temperature" ? 100 : limit > 0 ? limit : 0
    readonly property real peak: shown.length ? Math.max(...shown) : 0
    readonly property real low: shown.length ? Math.min(...shown) : 0
    readonly property real average: shown.length ? shown.reduce((sum, v) => sum + v, 0) / shown.length : 0
    readonly property real upper: ceiling > 0 ? ceiling : round(peak * 1.15)

    // The next tidy number up, in the unit's own steps.
    function round(value) {
        const base = unit === "rate" || unit === "bytes" ? 1048576 : 1
        const least = unit === "percent" ? 5 : unit === "temperature" ? 20 : 1
        const amount = Math.max(least, value / base)
        const power = Math.pow(10, Math.floor(Math.log(amount) / Math.LN10))
        const step = amount <= power ? 1 : amount <= 2 * power ? 2 : amount <= 4 * power ? 4 : amount <= 5 * power ? 5 : 10
        return step * power * base
    }
    function text(value) {
        if (unit === "percent") return format.number(value, value < 10 && value % 1 ? 1 : 0) + "%"
        if (unit === "temperature") return format.number(value, 0) + " °C"
        if (unit === "watts") return format.number(value, 0) + " W"
        if (unit === "bytes") return format.bytes(value)
        return format.rate(value)
    }
    // Shorter, for the side of the graph.
    function mark(value) {
        if (value === 0) return "0"
        if (unit === "temperature") return format.number(value, 0) + "°"
        if (unit === "rate" || unit === "bytes") {
            const mega = value / 1048576
            const short = mega >= 1024 ? format.number(mega / 1024, mega % 1024 ? 1 : 0) + "G"
                        : format.number(mega, mega < 10 && mega % 1 ? 1 : 0) + "M"
            return short
        }
        return text(value)
    }
    // A reading in full, with the bytes behind a share of something.
    function reading(value) {
        return text(value) + (unit === "percent" && total > 0 ? " · " + format.bytes(total * value / 100) : "")
    }
    function scales() {
        const auto = { value: 0, label: qsTr("Auto") }
        if (unit === "rate")
            return [auto].concat([1, 10, 100, 1000].map(m => ({ value: m * 1048576, label: mark(m * 1048576) + "B/s" })))
        const steps = unit === "percent" ? [100, 50, 25, 10] : unit === "temperature" ? [100, 80, 60]
            : full > 0 ? [full, full / 2, full / 4] : []
        return steps.map(v => ({ value: v, label: text(v) })).concat([auto])
    }

    spacing: 6

    Item {
        id: area
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: plot.least
        Layout.minimumHeight: 36
        // Time runs left to right in every language.
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        readonly property int gutter: 38
        readonly property int lines: height >= 150 ? 5 : height >= 56 ? 3 : 2

        Repeater {
            model: area.lines
            Item {
                required property int index
                readonly property real share: index / (area.lines - 1)
                // Where the graph itself draws this share of the top.
                y: Math.round(graph.height - 1.5 - share * (graph.height - 4))
                width: area.width
                Rectangle {
                    x: area.gutter
                    width: parent.width - x
                    height: 1
                    color: Qt.alpha(theme.foreground, parent.index === 0 ? 0.14 : 0.07)
                }
                Label {
                    width: area.gutter - 6
                    horizontalAlignment: Text.AlignRight
                    // Kept inside the card at the top and bottom.
                    y: parent.index === area.lines - 1 ? -3 : parent.index === 0 ? -height + 3 : -height / 2
                    text: plot.mark(plot.upper * parent.share)
                    font.pixelSize: 9
                    opacity: 0.5
                }
            }
        }
        Graph {
            id: graph
            x: area.gutter
            width: area.width - area.gutter
            height: area.height
            values: plot.values
            maximum: plot.upper
            color: plot.color
            slots: plot.slots
            guides: false
            dot: true
        }

        // The reading under the pointer.
        MouseArea {
            id: over
            x: graph.x
            width: graph.width
            height: graph.height
            hoverEnabled: true
            cursorShape: containsMouse && index >= 0 ? Qt.CrossCursor : Qt.ArrowCursor

            readonly property real step: graph.end / (plot.slots - 1)
            readonly property int ago: Math.max(0, Math.round((graph.end - mouseX) / Math.max(1, step)))
            readonly property int index: containsMouse ? (plot.values || []).length - 1 - ago : -1
            readonly property real value: index >= 0 && ago < plot.slots ? plot.values[index] : 0
            onClicked: if (index >= 0 && ago < plot.slots) backend.copy(plot.text(value))

            Item {
                visible: over.index >= 0 && over.ago < plot.slots
                x: graph.end - over.ago * over.step
                height: parent.height
                Rectangle { width: 1; height: parent.height; color: Qt.alpha(theme.foreground, 0.4) }
                Rectangle { x: -3; y: graph.level(over.value) - 3; width: 7; height: 7; radius: 4; color: plot.color }
                Rectangle {
                    // On whichever side there is room.
                    x: parent.x + width + 8 > over.width ? -width - 8 : 8
                    y: 2
                    width: told.implicitWidth + 12
                    height: told.implicitHeight + 8
                    radius: Math.min(4, theme.radius)
                    color: theme.colors.darker_background || theme.background
                    border.color: Qt.alpha(plot.color, 0.5)
                    Label {
                        id: told
                        anchors.centerIn: parent
                        text: plot.reading(over.value) + "  " + (over.ago === 0 ? qsTr("now") : qsTr("%1 s ago").arg(over.ago * 2))
                        font.pixelSize: 10
                    }
                }
            }
        }
    }

    // The figures and the two choices share a line where they fit, and take one
    // each where they don't.
    GridLayout {
        id: under
        visible: plot.details
        Layout.fillWidth: true
        Layout.fillHeight: false
        Layout.leftMargin: plot.width >= 240 ? area.gutter : 0
        readonly property real room: plot.width - Layout.leftMargin
        readonly property bool two: figures.implicitWidth + 12 + choices.implicitWidth > room
        columns: two ? 1 : 2
        columnSpacing: 12
        rowSpacing: 4

        Row {
            id: figures
            Layout.fillWidth: true
            spacing: 12
            Repeater {
                model: [
                    { name: qsTr("Low"), value: plot.low, wide: 420 },
                    { name: qsTr("Average"), value: plot.average, wide: 300 },
                    { name: qsTr("Peak"), value: plot.peak, wide: 0 }
                ]
                Row {
                    required property var modelData
                    visible: plot.width >= modelData.wide
                    spacing: 4
                    Label { text: parent.modelData.name; font.pixelSize: 10; opacity: 0.5 }
                    Value { text: plot.shown.length ? plot.text(parent.modelData.value) : "—"; font.pixelSize: 10 }
                }
            }
        }
        Row {
            id: choices
            Layout.alignment: Qt.AlignRight
            spacing: 6
            Chip {
                objectName: "scaleChip"
                options: plot.scales()
                current: plot.ceiling
                onChosen: value => {
                    plot.ceiling = value
                    if (plot.key !== "") backend.setChartScale(plot.key, value)
                }
            }
            Chip {
                objectName: "spanChip"
                visible: plot.width >= 200
                options: [{ value: 30, label: qsTr("%1 min").arg(1) }, { value: 60, label: qsTr("%1 min").arg(2) }, { value: 150, label: qsTr("%1 min").arg(5) }]
                current: backend.span
                onChosen: value => backend.span = value
            }
        }
    }
}
