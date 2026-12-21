import QtQuick
import qs.components

Item {
    id: root

    property string kind: "glass"
    property color col: "white"
    property real size: 22

    implicitWidth: root.size
    implicitHeight: root.size

    CFVI {
        visible: root.kind === "light" || root.kind === "dark"
        anchors.centerIn: parent
        size: root.size
        icon: root.kind === "light" ? "weather/sun.svg" : "notch/moon.svg"
        color: root.col
    }

    Item {
        visible: root.kind === "glass"
        anchors.centerIn: parent
        width: root.size
        height: root.size

        Rectangle {
            x: 0
            y: 0
            width: root.size * 0.66
            height: root.size * 0.66
            radius: root.size * 0.18
            color: "transparent"
            border.width: Math.max(1.5, root.size * 0.09)
            border.color: root.col
        }

        Rectangle {
            x: root.size * 0.34
            y: root.size * 0.34
            width: root.size * 0.66
            height: root.size * 0.66
            radius: root.size * 0.18
            color: Qt.rgba(root.col.r, root.col.g, root.col.b, 0.35)
            border.width: Math.max(1.5, root.size * 0.09)
            border.color: root.col
        }
    }

    // Auto: a circle, left half filled (light/dark split)
    Item {
        visible: root.kind === "auto"
        anchors.centerIn: parent
        width: root.size * 0.82
        height: root.size * 0.82

        Item {
            width: parent.width / 2
            height: parent.height
            clip: true

            Rectangle {
                width: root.size * 0.82
                height: root.size * 0.82
                radius: width / 2
                color: root.col
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "transparent"
            border.width: Math.max(1.5, root.size * 0.09)
            border.color: root.col
        }
    }
}
