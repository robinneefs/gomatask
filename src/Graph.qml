import QtQuick
import QtQuick.Shapes

// The last five minutes of one reading, newest at the right.
Item {
    id: graph
    property var values: []
    property real maximum: 100
    property color color: "white"
    readonly property int slots: 150

    function points(closed) {
        const list = values || []
        const top = Math.max(maximum, 0.000001)
        const result = []
        for (let i = 0; i < list.length; ++i) {
            const x = width * (slots - list.length + i) / (slots - 1)
            result.push(Qt.point(x, height - 1 - Math.min(1, list[i] / top) * (height - 2)))
        }
        if (closed && result.length) {
            result.unshift(Qt.point(result[0].x, height))
            result.push(Qt.point(width, height))
        }
        return result
    }

    clip: true
    // Time runs left to right in every language.
    LayoutMirroring.enabled: false

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            fillColor: Qt.alpha(graph.color, 0.16)
            PathPolyline { path: graph.width > 0 ? graph.points(true) : [] }
        }
        ShapePath {
            strokeColor: graph.color
            strokeWidth: 1.5
            fillColor: "transparent"
            PathPolyline { path: graph.width > 0 ? graph.points(false) : [] }
        }
    }
}
