import QtQuick
import Quickshell
import Quickshell.Io

// Builds this plugin's program once it is enabled, and again after each
// update. Nothing needs a password; missing build tools are offered in a
// terminal, where pacman can ask for one.
Item {
  id: root

  property string program   // what to build
  property string title     // what to call it
  property string script    // build-plugin's path
  property string source    // the folder with CMakeLists.txt
  property string icon      // for its notifications
  property bool ready: false
  // The shell keeps running the QML it already loaded, so a widget updated
  // under it needs a restart to show the new one.
  property bool restartsShell: false
  property bool updated: false // seen to change while running

  signal built()

  property bool missed: false // an update came in while a build was running
  function check() {
    if (build.running) { missed = true; return }
    if (!probe.running) probe.running = true
  }
  function notify(summary, body) {
    const sender = notifier.createObject(root, { command: ["notify-send", "--app-name=" + title, "--icon=" + icon, summary, body] })
    sender.running = true
  }

  Component.onCompleted: check()

  // `omarchy plugin update` moves the checkout, which git notes in its reflog.
  FileView {
    path: root.source + "/.git/logs/HEAD"
    watchChanges: true
    printErrors: false
    onFileChanged: { root.updated = true; settle.restart() }
  }
  Timer { id: settle; interval: 1500; onTriggered: root.check() }
  Timer { id: again; interval: 5000; onTriggered: root.check() }

  Process {
    id: probe
    command: [root.script, root.program, root.source, "--status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        const status = text.trim()
        if (status === "current") { root.ready = true; root.built() }
        else if (status === "build") { root.ready = false; build.running = true }
        else if (status === "needs-tools") tools.running = true
      }
    }
  }

  Process {
    id: build
    command: [root.script, root.program, root.source, "--quiet"]
    stderr: StdioCollector { id: errors; waitForEnd: true }
    onRunningChanged: if (running) root.notify(root.title, "Building. This takes about a minute.")
    onExited: code => {
      if (root.missed) { root.missed = false; again.restart() }
      if (code === 0) {
        root.ready = true
        root.built()
        if (root.updated && root.restartsShell) restart.running = true
        else root.notify(root.title, "Ready.")
      }
      else if (code === 3) tools.running = true
      // Another build is running, started by an update a moment earlier. Its result
      // may be for the version before this one, so look again once it is done;
      // without this the program stayed switched off after a quick second update.
      else if (code === 4) again.restart()
      else root.notify(root.title + " could not be built", errors.text.trim().split("\n").slice(-3).join("\n"))
    }
  }

  Process {
    id: tools
    command: ["notify-send", "--app-name=" + root.title, "--icon=" + root.icon, "--wait", "--action=add=Add them",
              root.title + " needs build tools", "They are added in a terminal."]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() === "add") {
        const quote = value => "'" + value.replace(/'/g, "'\\''") + "'"
        terminal.command = ["omarchy-launch-floating-terminal-with-presentation",
                            quote(root.script) + " " + quote(root.program) + " " + quote(root.source)]
        terminal.running = true
      }
    }
  }

  Process { id: terminal; onExited: root.check() }

  // Asked, not done: restarting blinks the whole bar.
  Process {
    id: restart
    command: ["notify-send", "--app-name=" + root.title, "--icon=" + root.icon, "--wait", "--action=restart=Restart bar",
              root.title + " was updated", "Restart the bar to see the new version."]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim() === "restart") Quickshell.execDetached(["omarchy", "restart", "shell"])
    }
  }

  Component { id: notifier; Process { onExited: destroy() } }
}
