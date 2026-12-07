import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "ggenie.gomatask"
  implicitWidth: vertical ? barSize : content.implicitWidth + Style.space(14)
  implicitHeight: vertical ? content.implicitHeight + Style.space(10) : barSize

  property var service: bar && bar.shell ? bar.shell.serviceFor(moduleName) : null
  // The look tool sets this to show readings without the service.
  property var preview: null
  readonly property var stats: preview ? preview.stats : service ? service.stats : ({})
  readonly property var history: preview ? preview.history : service ? service.history : ({})
  readonly property var apps: preview ? preview.apps : service ? service.apps : []
  readonly property bool broken: !preview && (!service || service.failed)

  property bool popupOpen: false
  property bool customizing: false

  readonly property var known: ["cpu", "gpu", "memory", "vram", "cpuTemperature", "gpuTemperature", "network", "disk"]
  readonly property var defaults: [{ id: "cpu", graph: true }, { id: "gpu", graph: true }, { id: "memory", graph: true }]
  // What was just chosen, until shell.json comes back with the same.
  property var chosen: null
  onSettingsChanged: chosen = null
  readonly property var readings: clean(chosen !== null ? chosen : setting("readings", defaults))
  readonly property bool hotTemperatures: setting("hotTemperatures", true) === true
  readonly property int hotAt: 80

  function clean(list) {
    const result = []
    const seen = {}
    for (let i = 0; list && i < list.length; ++i) {
      const entry = list[i]
      if (!entry || known.indexOf(entry.id) < 0 || seen[entry.id]) continue
      seen[entry.id] = true
      result.push({ id: entry.id, graph: entry.graph === true })
    }
    return result
  }

  // Temperatures that aren't on the bar join it while they run hot.
  readonly property var shown: {
    const list = readings.slice()
    if (hotTemperatures) {
      for (const id of ["cpuTemperature", "gpuTemperature"])
        if (stats[id] >= hotAt && !list.some(entry => entry.id === id))
          list.push({ id: id, graph: false })
    }
    return list
  }

  // The same color for each part of the machine as in the app.
  function tint(id) {
    const name = id === "cpu" || id === "cpuTemperature" ? "blue" : id === "gpu" || id === "gpuTemperature" || id === "vram" ? "green"
      : id === "memory" ? "magenta" : id === "network" ? "cyan" : "yellow"
    return (service && service.palette[name]) || (preview && preview.palette && preview.palette[name]) || Commons.Color.accent
  }

  function number(value, decimals) {
    return Commons.I18n.formatNumber(Number(value) || 0, decimals || 0)
  }
  function gigabytes(value) { return number((value || 0) / 1073741824, 1) + " GB" }
  function rate(value) {
    const megabytes = (value || 0) / 1048576
    return number(megabytes, megabytes < 10 ? 1 : 0) + " MB/s"
  }
  function memoryShare() { return stats.memoryTotal ? 100 * stats.memoryUsed / stats.memoryTotal : 0 }

  function label(id) {
    return id === "cpu" ? "CPU" : id === "gpu" ? "GPU" : id === "memory" ? "RAM" : id === "vram" ? "VRAM"
      : id === "cpuTemperature" ? "CPU" : id === "gpuTemperature" ? "GPU"
      : id === "network" ? "NET" : "DISK"
  }
  function value(id) {
    if (stats.cpu === undefined) return "–"
    if ((id === "gpu" || id === "vram" || id === "gpuTemperature") && !stats.hasGpu) return "–"
    if (id === "cpu") return number(stats.cpu) + "%"
    if (id === "gpu") return number(stats.gpu) + "%"
    if (id === "memory") return number(memoryShare()) + "%"
    if (id === "vram") return gigabytes(stats.vramUsed)
    if (id === "cpuTemperature" || id === "gpuTemperature") return stats[id] >= 0 ? number(stats[id]) + "°" : "–"
    if (id === "network") return rate((stats.netDown || 0) + (stats.netUp || 0))
    return rate((stats.diskRead || 0) + (stats.diskWrite || 0))
  }
  // The widest each value gets, so the bar doesn't shift as numbers change.
  function widest(id) {
    return id === "vram" ? "88.8 GB" : id === "network" || id === "disk" ? "888 MB/s"
      : id === "cpuTemperature" || id === "gpuTemperature" ? "88°" : "100%"
  }
  function alarming(id) {
    if (id === "cpuTemperature" || id === "gpuTemperature") return stats[id] >= hotAt
    if (id === "memory") return memoryShare() >= 90
    return false
  }
  function ceiling(id) {
    if (id === "network" || id === "disk")
      return Math.max(1048576, ...((history[id] || [0])))
    return 100
  }
  function title(id) {
    return catalog.t("reading." + id)
  }

  function save(list) {
    chosen = clean(list)
    Quickshell.execDetached(["omarchy", "bar", "set", moduleName, "readings", JSON.stringify(chosen), "--json"])
  }
  function toggleReading(id) {
    const list = readings.slice()
    const at = list.findIndex(entry => entry.id === id)
    if (at >= 0) {
      // An empty widget couldn't be clicked to bring anything back.
      if (list.length === 1) return
      list.splice(at, 1)
    } else {
      list.push({ id: id, graph: false })
    }
    save(list)
  }
  function toggleGraph(id) {
    save(readings.map(entry => entry.id === id ? { id: id, graph: !entry.graph } : entry))
  }
  function moveReading(id, step) {
    const list = readings.slice()
    const at = list.findIndex(entry => entry.id === id)
    const to = at + step
    if (at < 0 || to < 0 || to >= list.length) return
    list.splice(to, 0, list.splice(at, 1)[0])
    save(list)
  }

  function openApp() {
    close()
    Quickshell.execDetached(["omarchy-launch-or-focus", "^gomatask$", "uwsm-app -- gomatask"])
  }
  function open() { popupOpen = true }
  function close() { popupOpen = false; customizing = false }
  function toggle() { if (popupOpen) close(); else open() }

  // The app list is read only while some popup is open.
  property bool watching: false
  onPopupOpenChanged: {
    if (!service || watching === popupOpen) return
    watching = popupOpen
    service.viewers += popupOpen ? 1 : -1
  }
  Component.onDestruction: if (watching && service) service.viewers -= 1

  Commons.Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  IpcHandler {
    target: "ggenie.gomatask"
    function toggle(): void { root.toggle() }
    function customize(): void { root.open(); root.customizing = true }
  }

  Grid {
    id: content
    anchors.centerIn: parent
    columns: root.vertical ? 1 : root.shown.length
    columnSpacing: Style.space(10)
    rowSpacing: Style.space(6)
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter

    Repeater {
      model: root.shown
      Row {
        id: reading
        required property var modelData
        readonly property color tint: root.alarming(modelData.id) ? (root.bar ? root.bar.urgent : Commons.Color.urgent)
          : (root.bar ? root.bar.barForeground : Commons.Color.foreground)
        spacing: Style.space(5)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          visible: !root.vertical
          textFormat: Text.PlainText
          text: root.label(reading.modelData.id)
          color: root.alarming(reading.modelData.id) ? reading.tint : root.tint(reading.modelData.id)
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Math.round(Style.font.body * 0.8)
        }
        Area {
          anchors.verticalCenter: parent.verticalCenter
          visible: reading.modelData.graph && !root.vertical
          values: root.history[reading.modelData.id] || []
          maximum: root.ceiling(reading.modelData.id)
          width: Style.space(34)
          height: Style.space(14)
          slots: 20
          strokeWidth: 1.2
          color: root.alarming(reading.modelData.id) ? reading.tint : root.tint(reading.modelData.id)
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          width: root.vertical ? implicitWidth : metrics.advanceWidth
          horizontalAlignment: root.vertical ? Text.AlignHCenter : Text.AlignLeft
          textFormat: Text.PlainText
          // A narrow upright bar has room for the number alone.
          text: root.vertical ? root.value(reading.modelData.id).replace(/ ?(%|GB|MB\/s)$/, "") : root.value(reading.modelData.id)
          color: reading.tint
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body

          id: figure

          TextMetrics {
            id: metrics
            font: figure.font
            text: root.widest(reading.modelData.id)
          }
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: mouse => { if (mouse.button === Qt.RightButton) root.openApp(); else root.toggle() }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(body.item ? body.item.implicitHeight : 0)

    Loader {
      id: body
      width: parent.width
      active: popup.visible
      sourceComponent: Component {
        Card {
          widget: root
          strings: catalog
        }
      }
    }
  }
}
