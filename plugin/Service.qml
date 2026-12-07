import QtQuick
import Quickshell.Io

// One reader for every monitor's widget. It runs `gomatask watch`, and a
// second, costlier one for the app list while a popup is open.
Item {
  id: root

  property var shell: null
  property var manifest: null

  property var stats: ({})
  property var history: ({})
  property var apps: []
  property int viewers: 0
  property bool failed: false
  readonly property int samples: 30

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
    failed = false
    const series = {
      cpu: next.cpu,
      gpu: next.gpu,
      memory: next.memoryTotal ? 100 * next.memoryUsed / next.memoryTotal : 0,
      vram: next.vramTotal ? 100 * next.vramUsed / next.vramTotal : 0,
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
    command: ["gomatask", "watch"]
    running: true
    stdout: SplitParser {
      onRead: line => {
        const value = root.parse(line)
        if (value) root.take(value)
      }
    }
    onExited: { root.failed = true; retry.start() }
  }

  // Not found or crashed: try again now and then, never in a tight loop.
  Timer {
    id: retry
    interval: 15000
    onTriggered: totals.running = true
  }

  Process {
    command: ["gomatask", "watch", "--apps"]
    running: root.viewers > 0
    stdout: SplitParser {
      onRead: line => {
        const value = root.parse(line)
        if (value && Array.isArray(value.apps)) root.apps = value.apps.slice(0, 5)
      }
    }
    onRunningChanged: if (!running) root.apps = []
  }
}
