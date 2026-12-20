import QtQuick
import QtQuick.Layouts
import qs.services

// Top bar memory indicator: a little memory chip that fills up as RAM does,
// amber when memory is getting full, red when it's almost out (local patch).
Item {
    id: root

    signal toggleMemory(int xPos)

    readonly property int level: MemoryPressure.level
    readonly property color tint: level === 2 ? "#FF453A" : level === 1 ? "#FF9F0A" : "#FFFFFF"

    visible: ShellConfig.options.topbar.showMemory
             && (!ShellConfig.options.topbar.memoryOnlyWhenLow || level > 0)
    implicitWidth:  row.implicitWidth
    implicitHeight: 16

    RowLayout {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        Item {
            id: chip
            Layout.alignment: Qt.AlignVCenter
            implicitWidth:  18
            implicitHeight: 14

            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    x: 3 + index * 4
                    y: 0
                    width: 1.5
                    height: 2.5
                    color: root.tint
                }
            }
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    x: 3 + index * 4
                    y: 11.5
                    width: 1.5
                    height: 2.5
                    color: root.tint
                }
            }
            Rectangle {
                x: 0
                y: 2.5
                width: 18
                height: 9
                radius: 2
                color: "transparent"
                border.width: 1.3
                border.color: root.tint

                Rectangle {
                    x: 2
                    y: 2
                    height: parent.height - 4
                    width: Math.max(1, (parent.width - 4) * MemoryPressure.usedFraction)
                    radius: 1
                    color: root.tint
                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            visible:        root.level > 0
            text:           Math.round(MemoryPressure.usedFraction * 100) + "%"
            color:          root.tint
            font.family:    "SF Pro Text"
            font.pixelSize: 13
            renderType:     Text.NativeRendering
        }
    }

    MouseArea {
        anchors.fill:    parent
        anchors.margins: -4
        cursorShape:     Qt.PointingHandCursor
        onClicked:       root.toggleMemory(root.mapToItem(null, root.width / 2, 0).x)
    }
}
