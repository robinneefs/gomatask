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

    Repeater {
      model: root.widget.warnings
      Rectangle {
        id: warning
        required property var modelData
        width: parent.width
        height: Style.space(64)
        radius: root.corner
        color: Qt.alpha(Commons.Color.urgent, 0.12)
        border.color: Qt.alpha(Commons.Color.urgent, 0.4)

        Words {
          x: Style.space(10)
          y: Style.space(8)
          width: parent.width - x * 2
          elide: Text.ElideRight
          color: Commons.Color.urgent
          font.bold: true
          text: "\uf071  " + String(warning.modelData.name)
        }
        Words {
          x: Style.space(10)
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(10)
          opacity: 0.75
          font.pixelSize: root.small
          text: root.strings.t("warning." + (warning.modelData.kind === "cpu" ? "cpu" : "memory"))
            .arg(root.widget.amount(warning.modelData))
            .arg(Commons.I18n.formatNumber(Math.floor(warning.modelData.seconds / 60), 0))
        }
        Row {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(5)
          spacing: Style.space(4)
          Press { text: root.strings.t("show"); on: true; onClicked: root.widget.showApp(String(warning.modelData.key)) }
          Press { text: root.strings.t("ignore"); onClicked: root.widget.ignore(warning.modelData.process) }
        }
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
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width * 0.54
          height: parent.height - Style.space(16)
          guides: 2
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

  component Option: Item {
    id: option
    property alias text: words.text
    property bool checked: false
    property color mark: "transparent"
    property real indent: 0
    signal toggled()
    default property alias extra: extras.data
    width: parent ? parent.width : 0
    height: Style.space(30)

    ToggleSwitch {
      id: knob
      anchors.left: parent.left
      anchors.leftMargin: option.indent
      anchors.verticalCenter: parent.verticalCenter
      trackHeight: Style.space(16)
      checked: option.checked
      foreground: root.ink
      accent: root.accent
      onToggled: option.toggled()
    }
    Words {
      id: words
      anchors.left: knob.right
      anchors.leftMargin: Style.space(6)
      anchors.right: extras.left
      anchors.verticalCenter: parent.verticalCenter
      opacity: option.checked ? 1 : 0.55
      elide: Text.ElideRight
    }
    Row {
      id: extras
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
    }
  }

  // One of a few, with its name in front.
  component Pick: Item {
    id: pick
    property alias text: caption.text
    property var choices: []
    property string current
    signal picked(string key)
    width: parent ? parent.width : 0
    height: Style.space(32)

    Words {
      id: caption
      x: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
    }
    Row {
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(3)
      Repeater {
        model: pick.choices
        Press {
          required property string modelData
          text: root.strings.t("pick." + modelData)
          on: pick.current === modelData
          onClicked: pick.picked(modelData)
        }
      }
    }
  }

  // The choice of readings and how they look.
  Column {
    visible: root.widget.customizing
    width: parent.width
    spacing: Style.space(6)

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

    Surface {
      width: parent.width
      height: looks.implicitHeight + Style.space(8)
      Column {
        id: looks
        x: Style.space(2)
        y: Style.space(4)
        width: parent.width - x * 2
        Option {
          text: root.strings.t("colors")
          checked: root.widget.colored
          onToggled: root.widget.store("colors", !root.widget.colored)
        }
        Option {
          text: root.strings.t("icons")
          checked: root.widget.icons
          onToggled: root.widget.store("icons", !root.widget.icons)
        }
        Option {
          text: root.strings.t("hot").arg(root.widget.hotAt)
          checked: root.widget.hotTemperatures
          onToggled: root.widget.store("hotTemperatures", !root.widget.hotTemperatures)
        }
        Pick {
          text: root.strings.t("divider")
          choices: ["none", "line", "dot"]
          current: root.widget.divider
          onPicked: key => root.widget.store("divider", key)
        }
        Pick {
          text: root.strings.t("spacing")
          choices: ["tight", "normal", "roomy"]
          current: root.widget.density
          onPicked: key => root.widget.store("spacing", key)
        }
      }
    }

    Repeater {
      // Parts on the bar first, in their order there.
      model: root.widget.chosenGroups.concat(root.widget.groups.map(group => group.id)
        .filter(id => root.widget.chosenGroups.indexOf(id) < 0))
      Surface {
        id: section
        required property string modelData
        readonly property var members: root.widget.groups.find(group => group.id === modelData).members
        readonly property int at: root.widget.chosenGroups.indexOf(modelData)
        width: parent.width
        height: rows.implicitHeight + Style.space(8)

        Column {
          id: rows
          x: Style.space(2)
          y: Style.space(4)
          width: parent.width - x * 2

          Item {
            width: parent.width
            height: Style.space(26)
            PartIcon {
              id: glyph
              x: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              card: section.modelData === "gpu"
              glyph: root.widget.icon(section.members[0])
              color: root.widget.tint(section.members[0])
              family: Style.font.family
              size: Style.font.body
            }
            Caption {
              anchors.left: glyph.right
              anchors.leftMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: root.widget.label(section.members[0])
              opacity: 0.8
            }
            Row {
              anchors.right: parent.right
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(3)
              visible: section.at >= 0 && root.widget.chosenGroups.length > 1
              Press { text: "↑"; opacity: section.at > 0 ? 1 : 0.3; onClicked: root.widget.moveGroup(section.modelData, -1) }
              Press { text: "↓"; opacity: section.at < root.widget.chosenGroups.length - 1 ? 1 : 0.3; onClicked: root.widget.moveGroup(section.modelData, 1) }
            }
          }

          Repeater {
            model: section.members
            Option {
              id: choice
              required property string modelData
              readonly property var entry: root.widget.readings.find(item => item.id === modelData) || null
              indent: Style.space(14)
              text: root.widget.title(modelData)
              checked: entry !== null
              onToggled: root.widget.toggleReading(modelData)

              Press {
                visible: choice.entry !== null
                text: root.strings.t("graph")
                on: choice.entry !== null && choice.entry.graph
                onClicked: root.widget.toggleGraph(choice.modelData)
              }
            }
          }
        }
      }
    }
  }
}
