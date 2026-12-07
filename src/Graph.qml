import QtQuick
import QtQuick.Shapes

// The last two minutes of one reading, newest at the right.
Item {
    id: graph
    property var values: []
    property real maximum: 100
    property color color: "white"
    property bool dot: false // marks the latest reading
    property int slots: 60
    property bool guides: true
    readonly property real end: dot ? width - 5 : width
    function level(value) { return height - 1.5 - Math.min(1, value / Math.max(maximum, 0.000001)) * (height - 4) }

    // A curve through every sample that never swings past it, so a flat zero
    // stays flat and no peak is drawn higher than it was.
    function curve(all, closed) {
        // Only what fits; older readings would be drawn off the side.
        const list = all.length > slots ? all.slice(-slots) : all
        const n = list.length
        if (n < 2 || width <= 0 || height <= 0) return ""
        const step = end / (slots - 1)
        const x = i => end - (n - 1 - i) * step
        const y = i => level(list[i])
        const slope = []
        for (let i = 0; i < n; ++i) {
            const a = i > 0 ? y(i) - y(i - 1) : 0
            const b = i < n - 1 ? y(i + 1) - y(i) : 0
            slope.push(a * b > 0 ? 2 * a * b / (a + b) : 0)
        }
        let path = "M " + x(0) + " " + y(0)
        for (let i = 1; i < n; ++i)
            path += " C " + (x(i - 1) + step / 3) + " " + (y(i - 1) + slope[i - 1] / 3)
                  + " " + (x(i) - step / 3) + " " + (y(i) - slope[i] / 3) + " " + x(i) + " " + y(i)
        if (closed)
            path += " L " + x(n - 1) + " " + height + " L " + x(0) + " " + height + " Z"
        return path
    }

    clip: true
    // Time runs left to right in every language.
    LayoutMirroring.enabled: false

    // Guides, so a graph that has only just started doesn't look broken.
    Repeater {
        model: graph.guides ? 3 : 0
        Rectangle {
            required property int index
            y: Math.round(graph.height * (index + 1) / 3) - 1
            width: graph.width
            height: 1
            color: Qt.alpha(theme.foreground, index === 2 ? 0.09 : 0.045)
        }
    }

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: graph.height
                GradientStop { position: 0; color: Qt.alpha(graph.color, 0.32) }
                GradientStop { position: 1; color: Qt.alpha(graph.color, 0.02) }
            }
            PathSvg { path: graph.curve(graph.values || [], true) }
        }
        ShapePath {
            strokeColor: Qt.alpha(graph.color, 0.16)
            strokeWidth: 5
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: graph.curve(graph.values || [], false) }
        }
        ShapePath {
            strokeColor: graph.color
            strokeWidth: 1.6
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: graph.curve(graph.values || [], false) }
        }
    }

    Rectangle {
        visible: graph.dot && (graph.values || []).length > 1
        width: 10
        height: 10
        radius: 5
        x: graph.end - 5
        y: visible ? graph.level(graph.values[graph.values.length - 1]) - 5 : 0
        color: Qt.alpha(graph.color, 0.25)
        Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: graph.color }
    }
}
