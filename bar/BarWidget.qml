import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "ggenie.gomabar"
  implicitWidth: vertical ? barSize : content.implicitWidth + Style.space(17) + (alert.visible ? alert.width + partGap : 0)
  implicitHeight: vertical ? content.implicitHeight + Style.space(10) + (alert.visible ? alert.height + partGap : 0) : barSize

  // The bar underlines an open widget at about half its width unless told
  // otherwise; this one's underline spans all it shows.
  readonly property real openPanelIndicatorWidth: implicitWidth - Style.space(17)
  readonly property real openPanelIndicatorHeight: implicitHeight - Style.space(10)

  property var service: bar && bar.shell ? bar.shell.serviceFor(moduleName) : null
  // The look tool sets this to show readings without the service.
  property var preview: null
  readonly property var stats: preview ? preview.stats : service ? service.stats : ({})
  readonly property var history: preview ? preview.history : service ? service.history : ({})
  readonly property var apps: preview ? preview.apps : service ? service.apps : []
  readonly property bool broken: !preview && (!service || service.failed)
  readonly property var hogs: (preview ? preview.hogs : service ? service.hogs : null) || []
  // What was just ignored, until the reader stops reporting it.
  property var hushed: []
  readonly property var warnings: hogs.filter(hog => hog && hushed.indexOf(String(hog.process)) < 0)

  function amount(hog) {
    return hog.kind === "cpu" ? number(hog.value) + "%" : gigabytes(hog.value)
  }
  readonly property string reader: Quickshell.env("HOME") + "/.local/bin/gomabar"
  // Changes shown at once, until the reader reports the same.
  property var pending: ({})
  readonly property var reported: (preview ? preview.limits : service ? service.limits : null)
    || ({ enabled: true, cpu: 25, memory: 8, minutes: 3, quietGames: true, ignored: [] })
  readonly property var limits: Object.assign({}, reported, pending)
  onReportedChanged: {
    const left = {}
    for (const key in pending)
      if (JSON.stringify(reported[key]) !== JSON.stringify(pending[key])) left[key] = pending[key]
    pending = left
  }
  function later(key, value) {
    const next = Object.assign({}, pending)
    next[key] = value
    pending = next
  }
  function setLimit(name, value) {
    later(name, value)
    Quickshell.execDetached([reader, "set", name, String(Number(value))])
  }
  function ignore(process) {
    hushed = hushed.concat(String(process))
    later("ignored", (limits.ignored || []).filter(name => name !== process).concat(String(process)))
    Quickshell.execDetached([reader, "ignore", String(process)])
  }
  function unignore(process) {
    hushed = hushed.filter(name => name !== process)
    later("ignored", (limits.ignored || []).filter(name => name !== process))
    Quickshell.execDetached([reader, "unignore", String(process)])
  }
  // The chosen command, or GomaTask when it is installed, or else btop.
  readonly property string taskManager: String(option("taskManager", "")).trim()
  readonly property string launch: "if [ -n \"$1\" ]; then exec uwsm-app -- sh -c \"$1\"; fi; "
    + "if command -v gomatask >/dev/null; then "
    + "if [ -n \"$2\" ]; then gomatask select \"$2\"; fi; "
    + "exec omarchy-launch-or-focus '^gomatask$' \"uwsm-app -- gomatask ${2:+--select $2}\"; fi; "
    + "exec omarchy-launch-or-focus-tui btop"
  // Only GomaTask can be pointed at one app; the key goes into a command
  // line, so only a pid and start time pass.
  function showApp(key) {
    close()
    Quickshell.execDetached(["sh", "-c", launch, "sh", taskManager, /^[0-9]+:[0-9]+$/.test(key) ? key : ""])
  }

  property bool popupOpen: false
  property bool customizing: false
  property string section: "readings" // the Customize tab: readings, look or warnings

  // Readings belong to a part of the machine and share its label on the bar.
  readonly property var groups: [
    { id: "cpu", members: ["cpu", "cpuTemperature"] },
    { id: "gpu", members: ["gpu", "gpuTemperature", "vram", "gpuPower"] },
    { id: "memory", members: ["memory", "memoryUsed"] },
    { id: "network", members: ["network"] },
    { id: "disk", members: ["disk"] }
  ].concat(stats.battery !== undefined ? [{ id: "battery", members: ["battery"] }] : [])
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
  readonly property string divider: choice("divider", ["none", "line", "dot"], "none")
  readonly property string density: choice("spacing", ["tight", "normal", "roomy"], "normal")
  readonly property string brightness: choice("brightness", ["dim", "normal", "bright"], "normal")
  // Without colour, how strongly the names, icons and little graphs show
  // beside the numbers, which stay as they are.
  readonly property real monoInk: brightness === "dim" ? 0.4 : brightness === "bright" ? 0.9 : 0.55
  readonly property real monoGraph: brightness === "dim" ? 0.45 : brightness === "bright" ? 0.9 : 0.6
  function choice(name, allowed, fallback) {
    const value = option(name, fallback)
    return allowed.indexOf(value) >= 0 ? value : fallback
  }
  // The room between two parts; within one it is always less than this.
  readonly property int partGap: Style.space(density === "tight" ? 11 : density === "roomy" ? 22 : 16)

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
  // Plain flags, so the bar is rebuilt when one flips and not on every reading.
  readonly property bool cpuHot: hotTemperatures && stats.cpuTemperature >= hotAt
  readonly property bool gpuHot: hotTemperatures && stats.gpuTemperature >= hotAt
  readonly property var shown: {
    const list = readings.slice()
    for (const id of [cpuHot ? "cpuTemperature" : "", gpuHot ? "gpuTemperature" : ""])
      if (id && !list.some(entry => entry.id === id))
        list.push({ id: id, graph: false })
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
    const group = groupOf(id)
    const name = group === "cpu" ? "blue" : group === "gpu" ? "green" : group === "memory" ? "magenta"
      : group === "network" ? "cyan" : group === "battery" ? "green" : "yellow"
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
    return group === "cpu" ? "CPU" : group === "gpu" ? "GPU" : group === "memory" ? "RAM" : group === "network" ? "NET"
      : group === "battery" ? "BAT" : "DISK"
  }
  // Nerd Font: chip, memory module, up and down, hard disk. The graphics card
  // is drawn by PartIcon.
  function icon(id) {
    const group = groupOf(id)
    return group === "cpu" ? "\uf4bc" : group === "gpu" ? "" : group === "memory" ? "\uefc5"
      : group === "network" ? "\u{f04e2}" : group === "battery" ? "\u{f0079}" : "\u{f02ca}"
  }
  function value(id) {
    if (stats.cpu === undefined) return "–"
    if (groupOf(id) === "gpu" && !stats.hasGpu) return "–"
    if (id === "cpu") return number(stats.cpu) + "%"
    if (id === "battery") return stats.battery !== undefined ? number(stats.battery) + "%" : "–"
    // -1 where a driver doesn't report it.
    if ((id === "gpu" && stats.gpu < 0) || (id === "gpuPower" && stats.gpuWatts < 0)) return "–"
    if (id === "gpu") return number(stats.gpu) + "%"
    if (id === "memory") return number(memoryShare()) + "%"
    if (id === "memoryUsed") return gigabytes(stats.memoryUsed)
    if (id === "vram") return gigabytes(stats.vramUsed)
    if (id === "gpuPower") return number(stats.gpuWatts) + " W"
    if (id === "cpuTemperature" || id === "gpuTemperature") return stats[id] >= 0 ? number(stats[id]) + "°" : "–"
    if (id === "network") return rate((stats.netDown || 0) + (stats.netUp || 0))
    return rate((stats.diskRead || 0) + (stats.diskWrite || 0))
  }
  // On the bar a unit sits against its number, to save room.
  function barValue(id) { return value(id).replace(/ (?=GB|MB|W$)/, "") }
  function alarming(id) {
    if (id === "cpuTemperature" || id === "gpuTemperature") return stats[id] >= hotAt
    if (id === "memory" || id === "memoryUsed") return memoryShare() >= 90
    if (id === "battery") return stats.battery <= 15 && stats.batteryStatus === "Discharging"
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

  function openApp() { showApp("") }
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
    target: "ggenie.gomabar"
    function toggle(): void { root.toggle() }
    function customize(): void { root.open(); root.customizing = true }
  }

  readonly property color plain: bar ? bar.barForeground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent

  Grid {
    id: content
    anchors.centerIn: parent
    anchors.horizontalCenterOffset: alert.visible && !root.vertical ? (alert.width + root.partGap) / 2 : 0
    anchors.verticalCenterOffset: alert.visible && root.vertical ? (alert.height + root.partGap) / 2 : 0
    columns: root.vertical ? 1 : Math.max(1, root.shown.length)
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter

    Repeater {
      model: root.shown
      Grid {
        id: slot
        required property var modelData
        required property int index
        columns: root.vertical ? 1 : 2
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        // The space before every part but the first, with the divider, if
        // any, in its middle.
        Item {
          visible: slot.index > 0
          implicitWidth: root.vertical ? root.barSize : root.partGap + (root.divider === "none" ? 0 : Style.space(4))
          implicitHeight: root.vertical ? root.partGap : Style.space(16)

          Rectangle {
            anchors.centerIn: parent
            visible: root.divider !== "none"
            width: root.divider === "dot" ? Style.space(3) : root.vertical ? Math.round(root.barSize * 0.5) : 1
            height: root.divider === "dot" ? width : root.vertical ? 1 : Style.space(12)
            radius: root.divider === "dot" ? width / 2 : 0
            color: Qt.alpha(root.plain, root.divider === "dot" ? 0.45 : 0.25)
          }
        }

        Grid {
          id: part
          readonly property var modelData: slot.modelData
          readonly property bool alarmed: modelData.items.some(entry => root.alarming(entry.id))
          columns: root.vertical ? 1 : modelData.items.length + 1
          columnSpacing: Style.space(6)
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
          opacity: part.alarmed || root.colored ? 1 : root.monoInk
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
            // Level with the numbers, which sit low in their line.
            anchors.verticalCenterOffset: 1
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
              color: reading.alarmed ? root.urgent : root.colored ? root.tint(reading.modelData.id) : Qt.alpha(root.plain, root.monoGraph)
            }
            Text {
              id: figure
              anchors.verticalCenter: parent.verticalCenter
              // Grows at once, and shrinks only after staying short a while,
              // so the bar doesn't twitch as a number gains and loses a digit.
              property real held: 0
              width: root.vertical ? implicitWidth : Math.max(held, implicitWidth)
              onImplicitWidthChanged: {
                if (implicitWidth >= held) { held = implicitWidth; shrink.stop() }
                else if (!shrink.running) shrink.start()
              }
              Timer { id: shrink; interval: 20000; onTriggered: figure.held = figure.implicitWidth }
              horizontalAlignment: root.vertical ? Text.AlignHCenter : Text.AlignLeft
              textFormat: Text.PlainText
              // A narrow upright bar has room for the number alone.
              text: root.vertical ? root.value(reading.modelData.id).replace(/ ?(%|GB|MB\/s|W)$/, "") : root.barValue(reading.modelData.id)
              color: reading.alarmed ? root.urgent : root.plain
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
            }
          }
        }
      }
      }
    }
  }

  // While another bar popup is open, the bar hands a click on the bar to the
  // widgets registered as click targets and treats any other click as one that
  // dismisses. Without this, the first click on GomaBar only closed the other popup.
  property var registeredBar: null
  function triggerPress(button) { if (button === Qt.RightButton) root.openApp(); else root.toggle() }
  function syncClickRegistration() {
    if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(root)
    registeredBar = root.bar
    if (registeredBar && registeredBar.registerClickTarget) registeredBar.registerClickTarget(root)
  }
  onBarChanged: syncClickRegistration()
  Component.onCompleted: syncClickRegistration()
  Component.onDestruction: if (registeredBar && registeredBar.unregisterClickTarget) registeredBar.unregisterClickTarget(root)

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: mouse => root.triggerPress(mouse.button)
  }

  // The warning leads, and goes straight to the app it names.
  Row {
    id: alert
    readonly property var hog: root.warnings.length ? root.warnings[0] : null
    visible: hog !== null
    x: root.vertical ? (root.width - width) / 2 : Style.space(8)
    y: root.vertical ? Style.space(5) : (root.height - height) / 2
    spacing: Style.space(5)

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "\uf071"
      color: root.urgent
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.vertical
      width: Math.min(implicitWidth, Style.space(110))
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: alert.hog ? String(alert.hog.name) : ""
      color: root.urgent
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.vertical
      textFormat: Text.PlainText
      text: alert.hog ? root.amount(alert.hog).replace(" ", "") : ""
      color: root.urgent
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
    }
  }
  MouseArea {
    anchors.fill: alert
    anchors.margins: -Style.space(4)
    enabled: alert.visible
    cursorShape: Qt.PointingHandCursor
    onClicked: root.showApp(String(alert.hog.key))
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
