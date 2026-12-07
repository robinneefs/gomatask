import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A number with a button on each side.
RowLayout {
    id: stepper
    property string label
    property string shown
    property int value
    property int from
    property int to
    property int step: 1
    signal changed(int value)

    spacing: 6

    Label { Layout.fillWidth: true; text: stepper.label }
    ActionButton {
        implicitWidth: 28
        implicitHeight: 26
        centered: true
        text: "−"
        enabled: stepper.value > stepper.from
        onClicked: stepper.changed(Math.max(stepper.from, stepper.value - stepper.step))
    }
    Label {
        Layout.preferredWidth: 56
        horizontalAlignment: Text.AlignHCenter
        text: stepper.shown
    }
    ActionButton {
        implicitWidth: 28
        implicitHeight: 26
        centered: true
        text: "+"
        enabled: stepper.value < stepper.to
        onClicked: stepper.changed(Math.min(stepper.to, stepper.value + stepper.step))
    }
}
