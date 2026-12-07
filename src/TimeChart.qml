import QtQuick
import QtQuick.Controls
import QtQuick.Shapes

// One reading over a stretch of time, with gaps where nothing was recorded.
Item {
    id: chart
    property var points: []
    property string key
    property real from: 0
    property real to: 1
    property real step: 60 // seconds between neighbouring points
    property real maximum: 100
    property string suffix: "%"
    readonly property int gutter: 38
    property color color: "white"
    property real marked: -1 // the time under the pointer, or chosen
    signal pointed(real time)
    signal chosen(real time)

    function xOf(time) { return gutter + (width - gutter) * (time - from) / Math.max(1, to - from) }

    function path(closed) {
        if (width <= 0 || height <= 0) return ""
        const top = Math.max(maximum, 0.000001)
        const y = value => height - 1 - Math.min(1, value / top) * (height - 3)
        let result = "", first = 0, last = 0
        const finish = () => { if (closed && result) result += " L " + last + " " + height + " L " + first + " " + height + " Z" }
        let before = -1
        for (const point of points) {
            const px = xOf(point.time), py = y(point[key])
            if (before < 0 || point.time - before > step * 2.5) {
                finish()
                first = px
                // A lone point still shows as a short dash.
                result += " M " + px + " " + py + " L " + (px + 1) + " " + py
            } else {
                result += " L " + px + " " + py
            }
            last = px
            before = point.time
        }
        finish()
        return result
    }

    clip: true
    LayoutMirroring.enabled: false

    Repeater {
        model: 3
        Item {
            required property int index
            readonly property real share: index / 2
            y: Math.round(chart.height - 1 - share * (chart.height - 3))
            width: chart.width
            Rectangle {
                x: chart.gutter
                width: parent.width - x
                height: 1
                color: Qt.alpha(theme.foreground, parent.index === 0 ? 0.14 : 0.07)
            }
            Label {
                width: chart.gutter - 6
                horizontalAlignment: Text.AlignRight
                y: parent.index === 2 ? -3 : parent.index === 0 ? -height + 3 : -height / 2
                text: parent.index === 0 ? "0" : Math.round(chart.maximum * parent.share) + chart.suffix
                font.pixelSize: 9
                opacity: 0.5
            }
        }
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillColor: Qt.alpha(chart.color, 0.14)
            PathSvg { path: chart.path(true) }
        }
        ShapePath {
            strokeColor: chart.color
            strokeWidth: 1.4
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: chart.path(false) }
        }
    }
    Rectangle {
        visible: chart.marked >= 0
        x: chart.xOf(chart.marked)
        width: 1
        height: chart.height
        color: Qt.alpha(theme.foreground, 0.5)
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        function time(x) { return chart.from + (chart.to - chart.from) * Math.max(0, x - chart.gutter) / Math.max(1, chart.width - chart.gutter) }
        onPositionChanged: mouse => chart.pointed(time(mouse.x))
        onExited: chart.pointed(-1)
        onClicked: mouse => chart.chosen(time(mouse.x))
    }
}
