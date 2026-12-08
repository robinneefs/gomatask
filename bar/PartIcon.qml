import QtQuick
import QtQuick.Shapes

// The icon for a part of the machine. The font's graphics card is a flat strip
// half as tall as the other icons, so that one is drawn here to match them.
Item {
  id: icon
  property bool card: false
  property string glyph
  property color color: "white"
  property string family
  property int size: 14

  // One box for every icon, so each sits the same distance from what follows.
  implicitWidth: size
  implicitHeight: size

  // A glyph may paint past its advance, so it is centered by what it paints.
  TextMetrics {
    id: ink
    font: label.font
    text: icon.glyph
  }

  Text {
    id: label
    x: Math.round((icon.width - ink.tightBoundingRect.width) / 2 - ink.tightBoundingRect.x)
    anchors.verticalCenter: parent.verticalCenter
    visible: !icon.card
    textFormat: Text.PlainText
    text: icon.glyph
    color: icon.color
    font.family: icon.family
    font.pixelSize: icon.size
  }

  // Drawn on a 24 by 24 grid: bracket, board, fan and edge connector.
  Shape {
    width: 24
    height: 24
    visible: icon.card
    anchors.centerIn: parent
    // The connector below the board makes it look low beside the other icons.
    anchors.verticalCenterOffset: -1
    scale: icon.size / 24
    preferredRendererType: Shape.CurveRenderer
    LayoutMirroring.enabled: false

    ShapePath {
      strokeColor: icon.color
      strokeWidth: 2.3
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      PathSvg {
        path: "M2 3 V21 M2 5.5 H20.5 Q22.5 5.5 22.5 7.5 V15.5 Q22.5 17.5 20.5 17.5 H2 M6.5 17.5 V20.5 H12.5 V17.5"
              + " M10.4 11.5 a3 3 0 1 0 6 0 a3 3 0 1 0 -6 0"
      }
    }
  }
}
