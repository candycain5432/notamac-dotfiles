import QtQuick
import qs.services
import qs.ui.topbar.notch.parts

// The to-do list (the same one as the desktop's): tick tasks off, add new ones.
Card {
    id: root

    readonly property var pending: TasksState.pending
    readonly property color green: "#32D74B"

    function add() {
        var t = input.text.trim()
        if (t === "") return
        TasksState.addTask(t)
        input.text = ""
        list.positionViewAtBeginning()
    }

    IText {
        id: title
        x: 16
        y: 13
        text: I18n.tr("À faire")
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }

    IText {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: title.verticalCenter
        visible: root.pending.length > 0
        rounded: true
        text: root.pending.length
        color: "#8E8E93"
        font.pixelSize: 12
    }

    ListView {
        id: list
        x: 8
        y: 36
        width: parent.width - 16
        height: inputBox.y - y - 6
        clip: true
        spacing: 1
        model: root.pending
        boundsBehavior: Flickable.StopAtBounds

        delegate: Item {
            id: row
            required property var modelData
            property bool checking: false

            width: ListView.view.width
            height: 26

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: Qt.rgba(1, 1, 1, rowMa.containsMouse ? 0.06 : 0)
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Rectangle {
                id: box
                x: 7
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                radius: 8
                color: row.checking ? root.green : "transparent"
                border.width: row.checking ? 0 : 1.5
                border.color: rowMa.containsMouse ? "#C7C7CC" : "#6C6C70"
                Behavior on color { ColorAnimation { duration: 160 } }

                Glyph {
                    anchors.centerIn: parent
                    visible: row.checking
                    icon: "notch/check.svg"
                    tint: "#000000"
                    size: 11
                }
            }

            IText {
                x: box.x + box.width + 9
                width: parent.width - x - 6
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.text
                color: row.checking ? "#8E8E93" : "#F2F2F7"
                font.pixelSize: 13
                font.strikeout: row.checking
            }

            MouseArea {
                id: rowMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (row.checking) return
                    row.checking = true
                    doneTimer.start()
                }
            }

            Timer {
                id: doneTimer
                interval: 420
                onTriggered: TasksState.toggleTask(row.modelData.id)
            }
        }
    }

    // Rows scrolled under the input fade out instead of being cut.
    Rectangle {
        x: list.x
        width: list.width
        y: list.y + list.height - height
        height: 18
        visible: !list.atYEnd
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.066, 0.066, 0.066, 0) }
            GradientStop { position: 1.0; color: Qt.rgba(0.066, 0.066, 0.066, 1) }
        }
    }

    Column {
        anchors.centerIn: list
        visible: root.pending.length === 0
        spacing: 6

        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            icon: "notch/check-circle.svg"
            tint: root.green
            size: 22
        }
        IText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr("Rien à faire")
            color: "#8E8E93"
            font.pixelSize: 13
        }
    }

    // New task
    Rectangle {
        id: inputBox
        x: 10
        y: parent.height - height - 10
        width: parent.width - 20
        height: 30
        radius: 15
        color: Qt.rgba(1, 1, 1, input.activeFocus ? 0.13 : 0.07)
        border.width: input.activeFocus ? 1 : 0
        border.color: Qt.rgba(1, 1, 1, 0.18)
        Behavior on color { ColorAnimation { duration: 120 } }

        Glyph {
            id: plus
            x: 11
            anchors.verticalCenter: parent.verticalCenter
            icon: "notch/plus.svg"
            tint: input.activeFocus ? "#FFFFFF" : "#8E8E93"
            size: 13
        }

        TextInput {
            id: input
            x: plus.x + plus.width + 8
            width: parent.width - x - 12
            anchors.verticalCenter: parent.verticalCenter
            color: "#FFFFFF"
            selectionColor: Theme.accent
            selectedTextColor: "#FFFFFF"
            font.family: "SF Pro Text"
            font.pixelSize: 13
            clip: true
            selectByMouse: true
            maximumLength: 300
            Keys.onReturnPressed: root.add()
            Keys.onEnterPressed: root.add()
        }

        IText {
            x: input.x
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: I18n.tr("Ajouter une tâche")
            color: "#6C6C70"
            font.pixelSize: 13
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            onClicked: input.forceActiveFocus()
            visible: !input.activeFocus
        }
    }
}
