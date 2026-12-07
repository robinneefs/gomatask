import QtQuick

// A small history drawn as bars, newest at the right.
Item {
  id: spark
  property var values: []
  property real maximum: 100
  property color color: "white"
  property int bars: 12

  implicitWidth: bars * 3 - 1
  implicitHeight: 14
  LayoutMirroring.enabled: false

  Repeater {
    model: spark.bars
    Rectangle {
      required property int index
      readonly property var list: spark.values || []
      readonly property int at: list.length - spark.bars + index
      readonly property real share: at >= 0 ? Math.min(1, list[at] / Math.max(spark.maximum, 0.000001)) : 0

      x: index * spark.width / spark.bars
      width: Math.max(1, spark.width / spark.bars - 1)
      height: Math.max(1, Math.round(share * spark.height))
      y: spark.height - height
      color: spark.color
      opacity: at >= 0 ? 0.9 : 0.25
    }
  }
}
