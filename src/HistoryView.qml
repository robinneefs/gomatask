import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// What the machine did while nobody was looking.
Item {
    id: view
    required property var format

    property int minutes: 60
    property var record: ({ from: 0, to: 1, width: 60, points: [] })
    property var sessions: []
    property real hovered: -1
    property real picked: -1

    readonly property var points: record.points || []
    readonly property int gap: backend.pad
    readonly property bool narrow: width < 760
    readonly property real marked: hovered >= 0 ? hovered : picked
    // The point nearest the pointer or the picked time, else the latest.
    readonly property var shown: {
        if (!points.length) return null
        if (marked < 0) return points[points.length - 1]
        let best = points[0]
        for (const point of points)
            if (Math.abs(point.time - marked) < Math.abs(best.time - marked)) best = point
        return best
    }
    // The busiest stretches, apart from each other.
    readonly property var peaks: {
        const sorted = points.slice().sort((a, b) => b.cpuPeak - a.cpuPeak)
        const result = []
        const apart = Math.max(600, (record.to - record.from) / 20)
        for (const point of sorted) {
            if (result.length === 5 || point.cpuPeak < 1) break
            if (!result.some(other => Math.abs(other.time - point.time) < apart)) result.push(point)
        }
        return result
    }

    function load() {
        record = backend.historyRange(minutes)
        sessions = backend.gameSessions()
    }
    function clock(seconds) {
        translator.language
        const date = new Date(seconds * 1000)
        const locale = Qt.locale()
        return view.minutes > 1440 ? date.toLocaleString(locale, "ddd HH:mm") : date.toLocaleTimeString(locale, "HH:mm")
    }

    onVisibleChanged: if (visible) { picked = -1; load() }
    onMinutesChanged: { picked = -1; load() }
    Component.onCompleted: if (visible) load()
    Timer { interval: 15000; repeat: true; running: view.visible && !backend.hidden; onTriggered: view.load() }

    component Chart: Panel {
        id: panel
        property string key
        property real maximum: 100
        property string reading
        property string suffix: "%"
        note: reading
        big: true
        fill: true
        Layout.fillHeight: true
        TimeChart {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: backend.compact ? 48 : 80
            points: view.points
            key: panel.key
            from: view.record.from
            to: view.record.to
            step: view.record.width
            maximum: panel.maximum
            suffix: panel.suffix
            color: panel.tint
            marked: view.marked
            onPointed: time => view.hovered = time
            onChosen: time => view.picked = time
        }
    }

    Row {
        id: ranges
        x: view.gap
        y: view.gap
        spacing: 2
        Repeater {
            model: [
                { minutes: 60, label: qsTr("1 hour") },
                { minutes: 360, label: qsTr("6 hours") },
                { minutes: 1440, label: qsTr("24 hours") },
                { minutes: 10080, label: qsTr("7 days") }
            ]
            ActionButton {
                required property var modelData
                implicitHeight: backend.compact ? 26 : 32
                text: modelData.label
                checked: view.minutes === modelData.minutes
                onClicked: view.minutes = modelData.minutes
            }
        }
    }

    Label {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - 40)
        visible: view.points.length === 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        opacity: 0.55
        text: !backend.recording ? qsTr("Recording is switched off in Settings.")
            : qsTr("Nothing recorded yet. GomaBar writes a line every minute.")
    }

    Flickable {
        id: flick
        visible: view.points.length > 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: ranges.bottom
        anchors.bottom: parent.bottom
        contentHeight: page.height + view.gap * 2
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ThinScrollBar {}

        GridLayout {
            id: page
            x: view.gap
            y: view.gap
            width: flick.width - view.gap * 2
            height: Math.max(implicitHeight, flick.height - view.gap * 2)
            columns: view.narrow ? 1 : 2
            columnSpacing: view.gap
            rowSpacing: view.gap

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: view.gap

                Chart {
                    title: "CPU"
                    key: "cpu"
                    tint: theme.colors.blue || theme.accent
                    reading: view.shown ? view.format.percent(view.shown.cpu) : ""
                }
                Chart {
                    title: qsTr("MEMORY")
                    key: "memory"
                    tint: theme.colors.magenta || theme.accent
                    reading: view.shown ? view.format.percent(view.shown.memory) : ""
                }
                Chart {
                    title: "GPU"
                    key: "gpu"
                    tint: theme.colors.green || theme.accent
                    reading: view.shown ? view.format.percent(view.shown.gpu) : ""
                }
                Chart {
                    title: qsTr("CPU TEMPERATURE")
                    key: "cpuTemperature"
                    suffix: "°"
                    tint: theme.colors.red || theme.accent
                    reading: view.shown ? view.format.number(view.shown.cpuTemperature, 0) + " °C" : ""
                }
                Chart {
                    title: qsTr("GPU TEMPERATURE")
                    key: "gpuTemperature"
                    suffix: "°"
                    tint: theme.colors.yellow || theme.accent
                    reading: view.shown ? view.format.number(view.shown.gpuTemperature, 0) + " °C" : ""
                }
                RowLayout {
                    id: times
                    Layout.fillHeight: false
                    Label { Layout.leftMargin: 38 + backend.pad; text: view.clock(view.record.from); font.pixelSize: 10; opacity: 0.5; Layout.fillWidth: true }
                    Label { text: view.clock(view.record.to); font.pixelSize: 10; opacity: 0.5 }
                }
            }

            ColumnLayout {
                Layout.fillWidth: view.narrow
                Layout.preferredWidth: view.narrow ? -1 : 290
                Layout.maximumWidth: view.narrow ? Number.POSITIVE_INFINITY : 290
                Layout.fillHeight: !view.narrow
                // Beside the charts, it ends level with the last one, above the times.
                Layout.bottomMargin: view.narrow ? 0 : times.height + view.gap
                spacing: view.gap

                Panel {
                    objectName: "moment"
                    words: true
                    title: view.shown ? qsTr("AT %1").arg(view.clock(view.shown.time)) : ""
                    note: view.marked < 0 ? qsTr("latest") : ""
                    Repeater {
                        model: view.shown ? view.shown.apps.length : 0
                        RowLayout {
                            id: app
                            required property int index
                            readonly property var info: (view.shown && view.shown.apps[index]) || ({})
                            spacing: 8
                            Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: app.info.name || ""; elide: Text.ElideRight }
                            Value { text: view.format.percent(app.info.cpu || 0) }
                            Value { Layout.preferredWidth: 62; horizontalAlignment: Text.AlignRight; text: view.format.bytes(app.info.memory || 0); opacity: 0.55 }
                        }
                    }
                }
                Panel {
                    visible: view.peaks.length > 0
                    Layout.fillHeight: view.sessions.length === 0
                    title: qsTr("BUSIEST MOMENTS")
                    Repeater {
                        model: view.peaks.length
                        ActionButton {
                            id: peak
                            required property int index
                            readonly property var point: view.peaks[index] || null
                            Layout.fillWidth: true
                            implicitHeight: backend.compact ? 24 : 30
                            checked: point !== null && view.picked === point.time
                            text: point ? view.clock(point.time) + "  " + view.format.number(point.cpuPeak, 0) + "%  "
                                          + (point.apps.length ? point.apps[0].name : "").slice(0, 18) : ""
                            onClicked: view.picked = view.picked === point.time ? -1 : point.time
                        }
                    }
                }
                Panel {
                    visible: view.sessions.length > 0
                    words: true
                    title: qsTr("GAME SESSIONS")
                    Layout.fillHeight: true
                    tint: theme.colors.green || theme.accent
                    Repeater {
                        model: Math.min(5, view.sessions.length)
                        ColumnLayout {
                            id: session
                            required property int index
                            readonly property var info: view.sessions[index] || ({})
                            spacing: 1
                            Label {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: (session.info.name || "") + " · " + view.format.duration(session.info.seconds)
                            }
                            Label {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                font.pixelSize: 10
                                opacity: 0.55
                                text: qsTr("CPU %1% up to %2 °C · GPU %3% up to %4 °C")
                                    .arg(view.format.number(session.info.cpu, 0)).arg(view.format.number(session.info.cpuHottest, 0))
                                    .arg(view.format.number(session.info.gpu, 0)).arg(view.format.number(session.info.gpuHottest, 0))
                            }
                        }
                    }
                }
            }
        }
    }
}
