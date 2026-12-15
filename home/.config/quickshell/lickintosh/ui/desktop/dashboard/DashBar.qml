import QtQuick

// Thin rounded progress bar (value 0..1). No animation, to keep redraws cheap.
Item {
    id: b
    property var st
    property real value: 0
    implicitHeight: 4

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: b.st.track
    }
    Rectangle {
        height: parent.height
        width: Math.max(height, parent.width * Math.max(0, Math.min(1, b.value)))
        radius: height / 2
        color: b.st.mint
    }
}
