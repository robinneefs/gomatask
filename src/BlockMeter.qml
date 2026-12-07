import QtQuick

// A share of something as a row of small blocks.
Item {
    id: meter
    property real share: 0 // 0 to 1
    property color color: "white"
    property bool heat: false
    readonly property int count: Math.max(1, Math.floor((width + 2) / 6))
    // Anything above nothing lights one block.
    readonly property int lit: share <= 0.001 ? 0 : Math.max(1, Math.round(Math.min(1, share) * count))

    implicitHeight: 8

    Row {
        spacing: 2
        Repeater {
            model: meter.count
            Rectangle {
                required property int index
                readonly property real part: meter.count > 1 ? index / (meter.count - 1) : 0
                width: 4
                height: meter.height
                radius: 1
                color: index >= meter.lit ? Qt.alpha(theme.foreground, 0.08)
                     : meter.heat && part > 0.75 ? (theme.colors.red || meter.color)
                     : meter.heat && part > 0.5 ? (theme.colors.yellow || meter.color)
                     : Qt.alpha(meter.color, 0.55 + 0.45 * part)
            }
        }
    }
}
