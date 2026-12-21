import QtQuick

// Rounded horizontal bar. value: 0..1
Item {
    id: root

    property real value: 0
    property color color: "#BF5AF2"

    implicitHeight: 6

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.1)
    }

    Rectangle {
        height: parent.height
        width: Math.max(height, parent.width * Math.max(0, Math.min(1, root.value)))
        radius: height / 2
        color: root.color
        Behavior on width { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 300 } }
    }
}
