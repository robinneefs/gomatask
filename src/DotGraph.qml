import QtQuick

// Readings as a grid of dots, newest at the right. With a second series the
// graph is mirrored: the first grows up from the middle, the second down.
Canvas {
    id: graph
    property var values: []
    property var below: null
    property real maximum: 100
    property color color: "white"
    property color belowColor: color
    property bool heat: false // dots turn yellow, then red, as they climb
    readonly property int slots: backend.span
    onSlotsChanged: requestPaint()
    readonly property int pitch: 5
    readonly property color empty: Qt.alpha(theme.foreground, 0.07)
    readonly property color warm: theme.colors.yellow || color
    readonly property color hot: theme.colors.red || color

    // Time runs left to right in every language.
    LayoutMirroring.enabled: false

    onValuesChanged: requestPaint()
    onBelowChanged: requestPaint()
    onMaximumChanged: requestPaint()
    onColorChanged: requestPaint()
    onEmptyChanged: requestPaint()

    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
    function shade(base, part) {
        if (!heat) return Qt.alpha(base, 0.45 + 0.55 * part)
        return part < 0.55 ? mix(base, warm, part / 0.55) : mix(warm, hot, (part - 0.55) / 0.45)
    }
    // The reading under a column, between samples; -1 where there is none yet.
    function at(list, column, columns) {
        const index = list.length - 1 - (columns - 1 - column) * (slots - 1) / Math.max(1, columns - 1)
        if (index < 0) return -1
        const first = Math.floor(index)
        const next = Math.min(list.length - 1, first + 1)
        return list[first] + (list[next] - list[first]) * (index - first)
    }

    onPaint: {
        const context = getContext("2d")
        context.reset()
        const columns = Math.floor(width / pitch), rows = Math.floor(height / pitch)
        if (columns < 2 || rows < 2) return
        const left = width - columns * pitch + 1
        const parts = below ? [{ list: values || [], rows: Math.floor(rows / 2), base: color, up: true },
                               { list: below, rows: Math.floor(rows / 2), base: belowColor, up: false }]
                            : [{ list: values || [], rows: rows, base: color, up: true }]
        const middle = below ? Math.floor(rows / 2) * pitch : rows * pitch
        for (const part of parts) {
            const colors = []
            for (let r = 0; r < part.rows; ++r) colors.push(shade(part.base, part.rows > 1 ? r / (part.rows - 1) : 0))
            for (let c = 0; c < columns; ++c) {
                const value = at(part.list, c, columns)
                let lit = value < 0 ? 0 : Math.round(Math.min(1, value / Math.max(maximum, 0.000001)) * part.rows)
                // The line it all grows from is always there once there are readings.
                if (value >= 0 && lit === 0) lit = 1
                for (let r = 0; r < part.rows; ++r) {
                    context.fillStyle = r < lit ? colors[r] : empty
                    context.fillRect(left + c * pitch, part.up ? middle - (r + 1) * pitch : middle + r * pitch + 1, 3, 3)
                }
            }
        }
    }
}
