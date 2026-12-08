import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// One reader for every monitor's widget. It runs `gomabar watch`, and a
// second, costlier one for the app list while a popup is open.
Item {
  id: root

  property var shell: null
  property var manifest: null

  property var stats: ({})
  property var history: ({})
  property var apps: []
  property var hogs: []
  property var limits: null // the warning settings, as the reader last saw them
  property int viewers: 0
  property bool failed: false
  readonly property int samples: 30
  property var palette: ({})

  function local(path) { return decodeURIComponent(Qt.resolvedUrl(path).toString().replace(/^file:\/\//, "")) }
  readonly property string reader: Quickshell.env("HOME") + "/.local/bin/gomabar"

  Builder {
    id: builder
    program: "gomabar"
    title: "GomaBar"
    restartsShell: true
    icon: root.local("icon-symbolic.svg")
    script: root.local("build-plugin")
    source: root.local(".").replace(/\/$/, "")
    // A newly built reader replaces the running one.
    onBuilt: { totals.running = false; totals.running = Qt.binding(() => builder.ready) }
  }

  // The shell hands plugins only a few of the theme's colors, so the rest are
  // read from the theme itself, again whenever its main ones change.
  FileView {
    id: colors
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme/colors.toml"
    onLoaded: {
      const result = {}
      for (const line of text().split("\n")) {
        const match = line.match(/^\s*(blue|green|magenta|cyan|yellow)\s*=\s*["']?(#[0-9a-fA-F]{6})/)
        if (match) result[match[1]] = match[2]
      }
      root.palette = result
    }
  }
  Connections {
    target: Commons.Color
    function onAccentChanged() { repaint.restart() }
    function onBackgroundChanged() { repaint.restart() }
  }
  Timer { id: repaint; interval: 500; onTriggered: colors.reload() }

  function parse(line) {
    if (line.length > 20000) return null
    try {
      const value = JSON.parse(line)
      return value && typeof value === "object" ? value : null
    } catch (error) {
      return null
    }
  }

  function take(next) {
    stats = next
    if (next.limits && JSON.stringify(next.limits) !== JSON.stringify(limits)) limits = next.limits
    const found = Array.isArray(next.warnings) ? next.warnings.slice(0, 3) : []
    // Only when it differs, so the bar isn't rebuilt every two seconds.
    if (JSON.stringify(found) !== JSON.stringify(hogs)) hogs = found
    failed = false
    const series = {
      cpu: next.cpu,
      gpu: next.gpu,
      memory: next.memoryTotal ? 100 * next.memoryUsed / next.memoryTotal : 0,
      vram: next.vramTotal ? 100 * next.vramUsed / next.vramTotal : 0,
      gpuPower: next.gpuWatts,
      memoryUsed: next.memoryUsed,
      battery: next.battery,
      cpuTemperature: next.cpuTemperature,
      gpuTemperature: next.gpuTemperature,
      network: (next.netDown || 0) + (next.netUp || 0),
      disk: (next.diskRead || 0) + (next.diskWrite || 0)
    }
    const result = {}
    for (const key in series) {
      const list = (history[key] || []).slice(-(samples - 1))
      list.push(Number(series[key]) || 0)
      result[key] = list
    }
    history = result
  }

  Process {
    id: totals
    command: [root.reader, "watch"]
    running: builder.ready
    stdout: SplitParser {
      onRead: line => {
        const value = root.parse(line)
        if (value) root.take(value)
      }
    }
    onExited: if (builder.ready) { root.failed = true; retry.start() }
  }

  // Not found or crashed: try again now and then, never in a tight loop.
  Timer {
    id: retry
    interval: 15000
    onTriggered: totals.running = true
  }

  Process {
    command: [root.reader, "watch", "--apps"]
    running: builder.ready && root.viewers > 0
    stdout: SplitParser {
      onRead: line => {
        const value = root.parse(line)
        if (value && Array.isArray(value.apps)) root.apps = value.apps.slice(0, 5)
      }
    }
    onRunningChanged: if (!running) root.apps = []
  }
}
