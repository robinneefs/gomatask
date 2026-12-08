import QtQuick

// Puts the GomaTask app on this computer. It runs nothing in the background.
Item {
  property var manifest: null

  function local(path) { return decodeURIComponent(Qt.resolvedUrl(path).toString().replace(/^file:\/\//, "")) }

  Builder {
    program: "gomatask"
    title: "GomaTask"
    icon: parent.local("../share/gomatask-symbolic.svg")
    script: parent.local("build-plugin")
    source: parent.local("..").replace(/\/$/, "")
  }
}
