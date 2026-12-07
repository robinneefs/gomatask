import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What the widget's popup shows: the machine and its busiest apps, or the
// choice of readings.
Column {
  id: root
  required property var widget
  required property var strings

  readonly property color ink: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property int corner: Math.min(Style.space(6), Style.cornerRadius)
  readonly property int small: Math.round(Style.font.body * 0.85)
  spacing: Style.space(10)

  component Words: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component Surface: Rectangle {
    radius: root.corner
    color: Qt.alpha(root.ink, 0.045)
    border.color: Qt.alpha(root.ink, 0.08)
  }

  // A quiet button; `on` tints it with the accent.
  component Press: Rectangle {
    id: press
    property alias text: words.text
    property bool on: false
    signal clicked()
    implicitWidth: words.implicitWidth + Style.space(18)
    implicitHeight: Style.space(26)
    radius: root.corner
    color: on ? Qt.alpha(root.accent, area.containsMouse ? 0.28 : 0.16)
              : Qt.alpha(root.ink, area.containsMouse ? 0.12 : 0.05)
    border.color: on ? Qt.alpha(root.accent, 0.4) : Qt.alpha(root.ink, 0.07)
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
    Words { id: words; anchors.centerIn: parent; color: press.on ? root.accent : root.ink }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: press.clicked()
    }
  }

  component Caption: Words {
    font.pixelSize: root.small
    font.letterSpacing: 1.2
    opacity: 0.55
  }

  component Dot: Rectangle {
    implicitWidth: Style.space(7)
    implicitHeight: width
    radius: width / 2
  }

  // The machine.
  Column {
    visible: !root.widget.customizing
    width: parent.width
    spacing: Style.space(8)

    Item {
      width: parent.width
      height: Style.space(26)
      Words {
        anchors.verticalCenter: parent.verticalCenter
        text: "GomaTask"
        font.pixelSize: Math.round(Style.font.body * 1.2)
        font.bold: true
      }
      Press {
        anchors.right: parent.right
        text: root.strings.t("customize")
        onClicked: root.widget.customizing = true
      }
    }

    Words {
      width: parent.width
      visible: root.widget.broken
      wrapMode: Text.Wrap
      color: Commons.Color.urgent
      text: root.strings.t("broken")
    }

    Repeater {
      model: [
        { id: "cpu", detail: root.widget.stats.cpuTemperature >= 0 ? root.widget.number(root.widget.stats.cpuTemperature) + " °C" : "" },
        { id: "gpu", detail: root.widget.stats.hasGpu ? root.widget.number(root.widget.stats.gpuTemperature) + " °C · " + root.widget.gigabytes(root.widget.stats.vramUsed) : "" },
        { id: "memory", detail: root.widget.gigabytes(root.widget.stats.memoryUsed) + " / " + root.widget.gigabytes(root.widget.stats.memoryTotal) }
      ]
      Surface {
        id: meter
        required property var modelData
        readonly property color tint: root.widget.tint(modelData.id)
        width: parent.width
        height: Style.space(68)

        Dot {
          id: dot
          x: Style.space(11)
          anchors.verticalCenter: caption.verticalCenter
          color: meter.tint
        }
        Caption {
          id: caption
          anchors.left: dot.right
          anchors.leftMargin: Style.space(6)
          y: Style.space(8)
          text: root.widget.label(meter.modelData.id)
        }
        Words {
          x: Style.space(11)
          anchors.bottom: detail.top
          text: root.widget.value(meter.modelData.id)
          font.pixelSize: Math.round(Style.font.body * 1.6)
          font.weight: Font.DemiBold
          color: root.widget.alarming(meter.modelData.id) ? Commons.Color.urgent : root.ink
        }
        Words {
          id: detail
          x: Style.space(11)
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(5)
          text: meter.modelData.detail
          font.pixelSize: Math.round(Style.font.body * 0.78)
          opacity: 0.55
        }
        Area {
          anchors.right: parent.right
          anchors.rightMargin: 1
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 1
          width: parent.width * 0.54
          height: parent.height - Style.space(12)
          values: root.widget.history[meter.modelData.id] || []
          color: meter.tint
        }
      }
    }

    // Traffic, which has no ceiling to draw against.
    Row {
      width: parent.width
      spacing: Style.space(8)
      Repeater {
        model: [
          { id: "network", first: "↓ " + root.widget.rate(root.widget.stats.netDown), second: "↑ " + root.widget.rate(root.widget.stats.netUp) },
          { id: "disk", first: "R " + root.widget.rate(root.widget.stats.diskRead), second: "W " + root.widget.rate(root.widget.stats.diskWrite) }
        ]
        Surface {
          id: traffic
          required property var modelData
          width: (parent.width - parent.spacing) / 2
          height: Style.space(58)

          Column {
            anchors.fill: parent
            anchors.margins: Style.space(9)
            spacing: Style.space(2)
            Row {
              spacing: Style.space(6)
              Dot { anchors.verticalCenter: parent.verticalCenter; color: root.widget.tint(traffic.modelData.id) }
              Caption { text: root.widget.label(traffic.modelData.id) }
            }
            Words { text: traffic.modelData.first; font.pixelSize: root.small }
            Words { text: traffic.modelData.second; font.pixelSize: root.small; opacity: 0.65 }
          }
        }
      }
    }

    Caption { text: root.strings.t("busiest"); topPadding: Style.space(4) }

    // Always five rows tall, so the card doesn't jump when they arrive.
    Column {
      width: parent.width
      Repeater {
        model: 5
        Item {
          id: row
          required property int index
          readonly property var app: root.widget.apps[index] || null
          readonly property string name: app ? String(app.name) : ""
          width: parent.width
          height: Style.space(27)

          Image {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(18)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: row.app && row.app.icon ? Quickshell.iconPath(String(row.app.icon), true) : ""
          }
          Rectangle {
            anchors.fill: icon
            visible: row.app !== null && icon.status !== Image.Ready
            radius: root.corner
            color: Qt.alpha(root.accent, 0.18)
            Words {
              anchors.centerIn: parent
              text: row.name.charAt(0).toUpperCase()
              color: root.accent
              font.pixelSize: root.small
              font.bold: true
            }
          }
          Words {
            anchors.left: icon.right
            anchors.leftMargin: Style.space(9)
            anchors.right: share.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            text: row.app ? row.name : row.index === 0 ? root.strings.t("reading") : ""
            opacity: row.app ? 1 : 0.5
            elide: Text.ElideRight
          }
          Rectangle {
            id: share
            anchors.right: cpu.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(40)
            height: Style.space(4)
            radius: height / 2
            visible: row.app !== null
            color: Qt.alpha(root.ink, 0.08)
            Rectangle {
              height: parent.height
              radius: parent.radius
              width: !row.app || row.app.cpu < 0.05 ? 0 : Math.max(height, parent.width * Math.min(1, row.app.cpu / 100))
              color: row.app && row.app.cpu > 50 ? Commons.Color.urgent : root.accent
              Behavior on width { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
            }
          }
          Words {
            id: cpu
            anchors.right: memory.left
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(46)
            horizontalAlignment: Text.AlignRight
            text: row.app ? root.widget.number(row.app.cpu, 1) + "%" : ""
          }
          Words {
            id: memory
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(62)
            horizontalAlignment: Text.AlignRight
            opacity: 0.55
            text: row.app ? root.widget.gigabytes(row.app.memory) : ""
          }
        }
      }
    }

    Press {
      width: parent.width
      implicitHeight: Style.space(32)
      on: true
      text: root.strings.t("open")
      onClicked: root.widget.openApp()
    }
  }

  // The choice of readings.
  Column {
    visible: root.widget.customizing
    width: parent.width
    spacing: Style.space(5)

    Item {
      width: parent.width
      height: Style.space(30)
      Words {
        anchors.verticalCenter: parent.verticalCenter
        text: root.strings.t("customize.title")
        font.pixelSize: Math.round(Style.font.body * 1.2)
        font.bold: true
      }
      Press {
        anchors.right: parent.right
        on: true
        text: root.strings.t("done")
        onClicked: root.widget.customizing = false
      }
    }

    Repeater {
      // Shown ones first, in their order on the bar.
      model: root.widget.readings.map(entry => entry.id)
        .concat(root.widget.known.filter(id => !root.widget.readings.some(entry => entry.id === id)))
      Surface {
        id: choice
        required property string modelData
        readonly property int at: root.widget.readings.findIndex(entry => entry.id === modelData)
        readonly property bool on: at >= 0
        width: parent.width
        height: Style.space(40)
        color: Qt.alpha(root.ink, on ? 0.055 : 0.015)

        ToggleSwitch {
          id: toggle
          anchors.left: parent.left
          anchors.leftMargin: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          trackHeight: Style.space(18)
          checked: choice.on
          foreground: root.ink
          accent: root.accent
          onToggled: root.widget.toggleReading(choice.modelData)
        }
        Dot {
          id: mark
          anchors.left: toggle.right
          anchors.leftMargin: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          color: root.widget.tint(choice.modelData)
          opacity: choice.on ? 1 : 0.35
        }
        Words {
          anchors.left: mark.right
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: root.widget.title(choice.modelData)
          opacity: choice.on ? 1 : 0.5
        }
        Row {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(7)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(3)
          visible: choice.on
          Press {
            text: root.strings.t("graph")
            on: choice.on && root.widget.readings[choice.at].graph
            onClicked: root.widget.toggleGraph(choice.modelData)
          }
          Press { text: "↑"; opacity: choice.at > 0 ? 1 : 0.3; onClicked: root.widget.moveReading(choice.modelData, -1) }
          Press { text: "↓"; opacity: choice.at < root.widget.readings.length - 1 ? 1 : 0.3; onClicked: root.widget.moveReading(choice.modelData, 1) }
        }
      }
    }

    Words {
      width: parent.width
      topPadding: Style.space(4)
      wrapMode: Text.Wrap
      opacity: 0.55
      font.pixelSize: root.small
      text: root.strings.t("hot").arg(root.widget.hotAt)
      visible: root.widget.hotTemperatures
    }
  }
}
