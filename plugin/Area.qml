import QtQuick
import QtQuick.Shapes
import qs.Commons

// A smooth history with a soft fill, newest at the right.
Item {
  id: area
  property var values: []
  property real maximum: 100
  property color color: "white"
  property int slots: 30
  property real strokeWidth: 1.5

  implicitWidth: 34
  implicitHeight: 14
  clip: true
  LayoutMirroring.enabled: false

  // The curve never swings past a sample, so no peak is drawn higher than it
  // was.
  function curve(list, closed) {
    const shown = (list || []).slice(-slots)
    const n = shown.length
    if (n < 2 || width <= 0 || height <= 0) return ""
    const top = Math.max(maximum, 0.000001)
    const step = width / (slots - 1)
    const x = i => width - (n - 1 - i) * step
    const y = i => height - 1 - Math.min(1, shown[i] / top) * (height - 2)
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
    if (closed) path += " L " + x(n - 1) + " " + height + " L " + x(0) + " " + height + " Z"
    return path
  }

  // A baseline, so a graph that has only just started doesn't look missing.
  Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(area.color, 0.25) }

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      strokeColor: "transparent"
      fillGradient: LinearGradient {
        x1: 0; y1: 0; x2: 0; y2: area.height
        GradientStop { position: 0; color: Qt.alpha(area.color, 0.45) }
        GradientStop { position: 1; color: Qt.alpha(area.color, 0.04) }
      }
      PathSvg { path: area.curve(area.values, true) }
    }
    ShapePath {
      strokeColor: area.color
      strokeWidth: area.strokeWidth
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      PathSvg { path: area.curve(area.values, false) }
    }
  }
}
