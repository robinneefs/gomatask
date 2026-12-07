import QtQuick
import QtQuick.Controls
import QtQuick.Shapes

// A three-quarter gauge with its reading in the middle.
Column {
    id: dial
    property real share: 0 // 0 to 1
    property string reading
    property string label
    property color color: "white"
    property int size: 72
    property real swept: Math.max(0, Math.min(1, share)) * 270
    Behavior on swept { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
    spacing: 2

    component Arc: ShapePath {
        property real sweep: 270
        fillColor: "transparent"
        strokeWidth: 6
        capStyle: ShapePath.RoundCap
        PathAngleArc {
            centerX: dial.size / 2
            centerY: dial.size / 2
            radiusX: dial.size / 2 - 4
            radiusY: radiusX
            startAngle: 135
            sweepAngle: parent.sweep
        }
    }

    Item {
        width: dial.size
        height: dial.size
        anchors.horizontalCenter: parent.horizontalCenter
        LayoutMirroring.enabled: false
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "transparent"
                strokeColor: Qt.alpha(theme.foreground, 0.09)
                strokeWidth: 6
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: dial.size / 2; centerY: dial.size / 2
                    radiusX: dial.size / 2 - 4; radiusY: dial.size / 2 - 4
                    startAngle: 135; sweepAngle: 270
                }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: dial.swept > 0.5 ? dial.color : "transparent"
                strokeWidth: 6
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: dial.size / 2; centerY: dial.size / 2
                    radiusX: dial.size / 2 - 4; radiusY: dial.size / 2 - 4
                    startAngle: 135; sweepAngle: dial.swept
                }
            }
        }
        Label {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: dial.reading
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }
    Label {
        anchors.horizontalCenter: parent.horizontalCenter
        text: dial.label
        font.pixelSize: 10
        opacity: 0.55
    }
}
