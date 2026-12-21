import QtQuick
import qs.services

// Bouncing bars while music plays; flat when paused.
Item {
    id: root

    property bool playing: false
    property color color: "#FFFFFF"
    property int bars: 4
    property real barWidth: 3
    property real gap: 2

    implicitWidth: root.bars * root.barWidth + (root.bars - 1) * root.gap
    implicitHeight: 16

    Row {
        anchors.centerIn: parent
        spacing: root.gap

        Repeater {
            id: rep
            model: root.bars

            delegate: Rectangle {
                required property int index
                property real level: 0.22

                anchors.verticalCenter: parent.verticalCenter
                width: root.barWidth
                height: Math.max(root.barWidth, root.height * level)
                radius: root.barWidth / 2
                color: root.color

                Behavior on level { NumberAnimation { duration: 200; easing.type: Easing.InOutSine } }
                Behavior on color { ColorAnimation { duration: 400 } }
            }
        }
    }

    Timer {
        interval: 210
        repeat: true
        triggeredOnStart: true
        running: root.playing && root.visible && !GameMode.enabled
        onTriggered: {
            for (var i = 0; i < rep.count; i++) {
                var it = rep.itemAt(i)
                if (it) it.level = 0.3 + Math.random() * 0.7
            }
        }
        onRunningChanged: {
            if (running) return
            for (var i = 0; i < rep.count; i++) {
                var it = rep.itemAt(i)
                if (it) it.level = 0.22
            }
        }
    }
}
