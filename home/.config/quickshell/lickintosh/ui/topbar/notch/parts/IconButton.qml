import QtQuick
import qs.components

// Round icon button.
Item {
    id: root

    property string icon: ""
    // Filled player glyph instead of an icon: "play", "pause", "next", "prev"
    property string glyph: ""
    property color tint: "#FFFFFF"
    property color fill: Qt.rgba(1, 1, 1, 0.12)
    property real size: 30
    property real iconSize: 14
    property bool enabledBtn: true

    signal clicked()

    implicitWidth: root.size
    implicitHeight: root.size
    opacity: root.enabledBtn ? 1 : 0.35
    scale: ma.pressed ? 0.9 : 1

    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: ma.containsMouse ? Qt.rgba(root.fill.r, root.fill.g, root.fill.b, Math.min(1, root.fill.a * 1.7)) : root.fill
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Glyph {
        anchors.centerIn: parent
        visible: root.glyph === ""
        icon: root.icon
        tint: root.tint
        size: root.iconSize
    }

    PlayerGlyph {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.glyph === "play" ? 1 : 0
        visible: root.glyph !== ""
        width: root.iconSize * 0.95
        height: root.iconSize * 0.95
        kind: root.glyph === "" ? "play" : root.glyph
        col: root.tint
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabledBtn
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
