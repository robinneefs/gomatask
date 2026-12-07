import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons

// What the widget's card shows: the machine and its busiest apps, or the
// choice of readings.
Column {
  id: root
  required property var widget
  required property var strings

  readonly property color ink: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  spacing: Style.space(8)

  component Words: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component Chip: Rectangle {
    property alias text: words.text
    property bool on: false
    signal clicked()
    implicitWidth: words.implicitWidth + Style.space(18)
    implicitHeight: words.implicitHeight + Style.space(10)
    radius: Style.cornerRadius
    color: on ? Qt.alpha(root.accent, 0.2) : Qt.alpha(root.ink, area.containsMouse ? 0.12 : 0.06)
    Words { id: words; anchors.centerIn: parent; color: parent.on ? root.accent : root.ink }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: parent.clicked()
    }
  }

  // The machine.
  Column {
    visible: !root.widget.customizing
    width: parent.width
    spacing: Style.space(8)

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
      Item {
        id: meter
        required property var modelData
        width: parent.width
        height: Style.space(38)

        Words { id: name; text: root.widget.label(meter.modelData.id); font.bold: true }
        Words {
          anchors.left: name.right
          anchors.leftMargin: Style.space(8)
          anchors.baseline: name.baseline
          text: meter.modelData.detail
          opacity: 0.55
          font.pixelSize: Math.round(Style.font.body * 0.85)
        }
        Words {
          anchors.top: name.bottom
          anchors.topMargin: Style.space(2)
          text: root.widget.value(meter.modelData.id)
          font.pixelSize: Math.round(Style.font.body * 1.35)
        }
        Spark {
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(3)
          bars: 30
          width: Style.space(150)
          height: Style.space(28)
          values: root.widget.history[meter.modelData.id] || []
          color: root.accent
        }
      }
    }

    Rectangle { width: parent.width; height: 1; color: Qt.alpha(root.ink, 0.12) }
    Words { text: root.strings.t("busiest"); opacity: 0.55; font.pixelSize: Math.round(Style.font.body * 0.85) }

    // Always five rows tall, so the card doesn't jump when they arrive.
    Column {
      width: parent.width
      Repeater {
        model: 5
        Item {
          id: row
          required property int index
          readonly property var app: root.widget.apps[index] || null
          width: parent.width
          height: Style.space(24)

          Image {
            id: icon
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(16)
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: row.app && row.app.icon ? Quickshell.iconPath(String(row.app.icon), true) : ""
          }
          Words {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(24)
            anchors.right: cpu.left
            anchors.rightMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
            text: row.app ? String(row.app.name) : row.index === 0 ? root.strings.t("reading") : ""
            opacity: row.app ? 1 : 0.5
            elide: Text.ElideRight
          }
          Words {
            id: cpu
            anchors.right: memory.left
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(56)
            horizontalAlignment: Text.AlignRight
            text: row.app ? root.widget.number(row.app.cpu, 1) + "%" : ""
          }
          Words {
            id: memory
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(72)
            horizontalAlignment: Text.AlignRight
            opacity: 0.6
            text: row.app ? root.widget.gigabytes(row.app.memory) : ""
          }
        }
      }
    }

    Row {
      spacing: Style.space(6)
      Chip { text: root.strings.t("open"); on: true; onClicked: root.widget.openApp() }
      Chip { text: root.strings.t("customize"); onClicked: root.widget.customizing = true }
    }
  }

  // The choice of readings.
  Column {
    visible: root.widget.customizing
    width: parent.width
    spacing: Style.space(4)

    Words { text: root.strings.t("customize.title"); font.bold: true; bottomPadding: Style.space(4) }

    Repeater {
      // Shown ones first, in their order on the bar.
      model: root.widget.readings.map(entry => entry.id)
        .concat(root.widget.known.filter(id => !root.widget.readings.some(entry => entry.id === id)))
      Item {
        id: choice
        required property string modelData
        readonly property int at: root.widget.readings.findIndex(entry => entry.id === modelData)
        readonly property bool on: at >= 0
        width: parent.width
        height: Style.space(30)

        Chip {
          id: toggle
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: choice.on ? "✓" : " "
          on: choice.on
          onClicked: root.widget.toggleReading(choice.modelData)
        }
        Words {
          anchors.left: toggle.right
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: root.widget.title(choice.modelData)
          opacity: choice.on ? 1 : 0.55
        }
        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(3)
          visible: choice.on
          Chip {
            text: root.strings.t("graph")
            on: choice.on && root.widget.readings[choice.at].graph
            onClicked: root.widget.toggleGraph(choice.modelData)
          }
          Chip { text: "↑"; opacity: choice.at > 0 ? 1 : 0.3; onClicked: root.widget.moveReading(choice.modelData, -1) }
          Chip { text: "↓"; opacity: choice.at < root.widget.readings.length - 1 ? 1 : 0.3; onClicked: root.widget.moveReading(choice.modelData, 1) }
        }
      }
    }

    Words {
      width: parent.width
      topPadding: Style.space(4)
      wrapMode: Text.Wrap
      opacity: 0.55
      font.pixelSize: Math.round(Style.font.body * 0.85)
      text: root.strings.t("hot").arg(root.widget.hotAt)
      visible: root.widget.hotTemperatures
    }
    Chip { text: root.strings.t("done"); on: true; onClicked: root.widget.customizing = false }
  }
}
