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

  // Readings belong to a part of the machine and share its label on the bar.
  readonly property var groups: [
    { id: "cpu", members: ["cpu", "cpuTemperature"] },
    { id: "gpu", members: ["gpu", "gpuTemperature", "vram", "gpuPower"] },
    { id: "memory", members: ["memory", "memoryUsed"] },
    { id: "network", members: ["network"] },
    { id: "disk", members: ["disk"] }
  ]
  readonly property var defaults: [{ id: "cpu", graph: true }, { id: "gpu", graph: true }, { id: "memory", graph: true }]
  // What was just chosen, until shell.json comes back with the same.
  property var chosen: ({})
  // Only when something is pending: a fresh empty object counts as a change.
  onSettingsChanged: if (Object.keys(chosen).length) chosen = ({})
  function option(name, fallback) {
    return chosen[name] !== undefined ? chosen[name] : setting(name, fallback)
  }
  readonly property var readings: clean(option("readings", defaults))
  readonly property bool colored: option("colors", true) === true
  readonly property bool icons: option("icons", false) === true
  readonly property bool hotTemperatures: option("hotTemperatures", true) === true
  readonly property int hotAt: 80

  function groupOf(id) {
    const found = groups.find(group => group.members.indexOf(id) >= 0)
    return found ? found.id : ""
  }

  // Known readings only, once each, with a part's readings kept together: the
  // parts in the order first seen, their readings in a fixed one.
  function clean(list) {
    const graph = {}
    const order = []
    for (let i = 0; list && i < list.length; ++i) {
      const entry = list[i]
      const group = entry ? groupOf(entry.id) : ""
      if (!group || graph[entry.id] !== undefined) continue
      graph[entry.id] = entry.graph === true
      if (order.indexOf(group) < 0) order.push(group)
    }
    const result = []
    for (const id of order)
      for (const member of groups.find(group => group.id === id).members)
        if (graph[member] !== undefined) result.push({ id: member, graph: graph[member] })
    return result
  }

  // The bar's parts, each with its readings. Temperatures that aren't chosen
  // join their part while they run hot.
  readonly property var shown: {
    const list = readings.slice()
    if (hotTemperatures) {
      for (const id of ["cpuTemperature", "gpuTemperature"])
        if (stats[id] >= hotAt && !list.some(entry => entry.id === id))
          list.push({ id: id, graph: false })
    }
    const result = []
    for (const entry of clean(list)) {
      const group = groupOf(entry.id)
      if (!result.length || result[result.length - 1].id !== group) result.push({ id: group, items: [] })
      result[result.length - 1].items.push(entry)
    }
    return result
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
    const group = groupOf(id)
    return group === "cpu" ? "CPU" : group === "gpu" ? "GPU" : group === "memory" ? "RAM" : group === "network" ? "NET" : "DISK"
  }
  // Nerd Font: chip, memory module, up and down, hard disk. The graphics card
  // is drawn by PartIcon.
  function icon(id) {
    const group = groupOf(id)
    return group === "cpu" ? "\uf4bc" : group === "gpu" ? "" : group === "memory" ? "\uefc5"
      : group === "network" ? "\u{f04e2}" : "\u{f02ca}"
  }
  function value(id) {
    if (stats.cpu === undefined) return "–"
    if (groupOf(id) === "gpu" && !stats.hasGpu) return "–"
    if (id === "cpu") return number(stats.cpu) + "%"
    if (id === "gpu") return number(stats.gpu) + "%"
    if (id === "memory") return number(memoryShare()) + "%"
    if (id === "memoryUsed") return gigabytes(stats.memoryUsed)
    if (id === "vram") return gigabytes(stats.vramUsed)
    if (id === "gpuPower") return number(stats.gpuWatts) + " W"
    if (id === "cpuTemperature" || id === "gpuTemperature") return stats[id] >= 0 ? number(stats[id]) + "°" : "–"
    if (id === "network") return rate((stats.netDown || 0) + (stats.netUp || 0))
    return rate((stats.diskRead || 0) + (stats.diskWrite || 0))
  }
  // The widest each value gets, so the bar doesn't shift as numbers change.
  function widest(id) {
    return id === "vram" || id === "memoryUsed" ? "88.8 GB" : id === "network" || id === "disk" ? "888 MB/s"
      : id === "gpuPower" ? "888 W" : id === "cpuTemperature" || id === "gpuTemperature" ? "88°" : "88%"
  }
  function alarming(id) {
    if (id === "cpuTemperature" || id === "gpuTemperature") return stats[id] >= hotAt
    if (id === "memory" || id === "memoryUsed") return memoryShare() >= 90
    return false
  }
  function ceiling(id) {
    if (id === "network" || id === "disk") return Math.max(1048576, ...((history[id] || [0])))
    if (id === "gpuPower") return Math.max(100, ...((history[id] || [0])))
    if (id === "memoryUsed") return stats.memoryTotal || 100
    return 100
  }
  function title(id) {
    return catalog.t("reading." + id)
  }

  function store(name, value) {
    const next = Object.assign({}, chosen)
    next[name] = value
    chosen = next
    Quickshell.execDetached(["omarchy", "bar", "set", moduleName, name, JSON.stringify(value), "--json"])
  }
  function save(list) { store("readings", clean(list)) }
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
  // The parts that have something on the bar, left to right.
  readonly property var chosenGroups: readings.map(entry => groupOf(entry.id)).filter((id, at, all) => all.indexOf(id) === at)
  function moveGroup(id, step) {
    const order = chosenGroups.slice()
    const at = order.indexOf(id)
    const to = at + step
    if (at < 0 || to < 0 || to >= order.length) return
    order.splice(to, 0, order.splice(at, 1)[0])
    const list = []
    for (const group of order) list.push(...readings.filter(entry => groupOf(entry.id) === group))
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

  readonly property color plain: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent

  Grid {
    id: content
    anchors.centerIn: parent
    columns: root.vertical ? 1 : root.shown.length
    columnSpacing: Style.space(19)
    rowSpacing: Style.space(8)
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter

    Repeater {
      model: root.shown
      Grid {
        id: part
        required property var modelData
        readonly property bool alarmed: modelData.items.some(entry => root.alarming(entry.id))
        columns: root.vertical ? 1 : modelData.items.length + 1
        columnSpacing: Style.space(5)
        rowSpacing: Style.space(2)
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        // One name or icon for all of this part's readings. An upright bar
        // has room for the icon only.
        Item {
          id: heading
          readonly property string first: part.modelData.items[0].id
          readonly property color ink: part.alarmed ? root.urgent : root.colored ? root.tint(first) : root.plain
          visible: !root.vertical || root.icons
          opacity: part.alarmed || root.colored ? 1 : 0.55
          implicitWidth: root.icons ? symbol.implicitWidth : word.implicitWidth
          implicitHeight: root.icons ? symbol.implicitHeight : word.implicitHeight

          Text {
            id: word
            anchors.centerIn: parent
            visible: !root.icons
            textFormat: Text.PlainText
            text: root.label(heading.first)
            color: heading.ink
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Math.round(Style.font.body * 0.8)
          }
          PartIcon {
            id: symbol
            anchors.centerIn: parent
            visible: root.icons
            card: part.modelData.id === "gpu"
            glyph: root.icon(heading.first)
            color: heading.ink
            family: root.bar ? root.bar.fontFamily : Style.font.family
            size: Math.round(Style.font.body * 1.3)
          }
        }

        Repeater {
          model: part.modelData.items
          Row {
            id: reading
            required property var modelData
            readonly property bool alarmed: root.alarming(modelData.id)
            spacing: Style.space(4)

            Area {
              anchors.verticalCenter: parent.verticalCenter
              visible: reading.modelData.graph && !root.vertical
              values: root.history[reading.modelData.id] || []
              maximum: root.ceiling(reading.modelData.id)
              width: Style.space(36)
              height: Style.space(16)
              slots: 20
              strokeWidth: 1.2
              color: reading.alarmed ? root.urgent : root.colored ? root.tint(reading.modelData.id) : Qt.alpha(root.plain, 0.6)
            }
            Text {
              id: figure
              anchors.verticalCenter: parent.verticalCenter
              width: root.vertical ? implicitWidth : metrics.advanceWidth
              horizontalAlignment: root.vertical ? Text.AlignHCenter : Text.AlignLeft
              textFormat: Text.PlainText
              // A narrow upright bar has room for the number alone.
              text: root.vertical ? root.value(reading.modelData.id).replace(/ ?(%|GB|MB\/s|W)$/, "") : root.value(reading.modelData.id)
              color: reading.alarmed ? root.urgent : root.plain
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body

              TextMetrics {
                id: metrics
                font: figure.font
                // What it shows now, but never narrower than usual for it.
                text: root.value(reading.modelData.id).length > root.widest(reading.modelData.id).length
                  ? root.value(reading.modelData.id) : root.widest(reading.modelData.id)
              }
            }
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

    Flickable {
      anchors.fill: parent
      contentHeight: body.item ? body.item.implicitHeight : 0
      boundsBehavior: Flickable.StopAtBounds
      clip: true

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
}
