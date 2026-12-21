import QtQuick

// Capsule button with a label and an optional icon.
Item {
    id: root

    property string text: ""
    property string icon: ""
    property color textColor: "#FFFFFF"
    property color fill: Qt.rgba(1, 1, 1, 0.12)
    property real fontSize: 12
    property bool bold: false
    property real h: 28
    property real padX: 12

    signal clicked()

    implicitWidth: row.implicitWidth + 2 * root.padX
    implicitHeight: root.h
    scale: ma.pressed ? 0.95 : 1

    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: ma.containsMouse ? Qt.rgba(root.fill.r, root.fill.g, root.fill.b, Math.min(1, root.fill.a * 1.6)) : root.fill
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5

        Glyph {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            icon: root.icon
            tint: root.textColor
            size: root.fontSize
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.textColor
            font.family: "SF Pro Text"
            font.pixelSize: root.fontSize
            font.weight: root.bold ? Font.DemiBold : Font.Medium
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
