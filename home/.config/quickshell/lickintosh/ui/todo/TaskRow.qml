pragma ComponentBehavior: Bound

import QtQuick
import qs.components
import qs.services

// One to-do in the To-Do app (todo.qml): tick circle, title and description
// you edit in place, a grip to drag it to another place, a delete button.
// Edits are saved when you press Enter or click away; Esc puts the text back.
Item {
    id: row

    required property int index
    required property var tid
    required property string title
    required property string note
    required property bool done

    property bool reorderable: false   // shows the grip (pending tasks)
    property bool lifted: false        // being dragged

    readonly property bool editing: titleEdit.activeFocus || noteEdit.activeFocus
    readonly property bool hovered: hover.hovered

    signal gripPressed()
    signal gripMoved(real sceneY)
    signal gripReleased()
    signal removeRequested()
    signal moveRequested(int by)       // Alt + up/down while editing
    signal editingFinished()           // Enter or Esc: give focus back to the window

    implicitHeight: Math.max(44, textColumn.implicitHeight + 22)
    height: implicitHeight
    z: row.lifted ? 10 : 0

    function editTitle() {
        titleEdit.forceActiveFocus()
        titleEdit.cursorPosition = titleEdit.length
    }

    function commitTitle() {
        var t = titleEdit.text.trim()
        if (t !== "" && t !== row.title)
            TasksState.updateTask(row.tid, { text: t })
        titleEdit.text = Qt.binding(function() { return row.title })
    }

    function commitNote() {
        var n = noteEdit.text.trim()
        if (n !== row.note)
            TasksState.updateTask(row.tid, { description: n })
        noteEdit.text = Qt.binding(function() { return row.note })
    }

    function handleKeys(event, isNote) {
        if ((event.modifiers & Qt.AltModifier) && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
            row.moveRequested(event.key === Qt.Key_Up ? -1 : 1)
            event.accepted = true
        } else if (event.key === Qt.Key_Escape) {
            if (isNote) noteEdit.text = Qt.binding(function() { return row.note })
            else titleEdit.text = Qt.binding(function() { return row.title })
            row.editingFinished()
            event.accepted = true
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                   && !(isNote && (event.modifiers & Qt.ShiftModifier))) {
            row.editingFinished()     // focus leaves, which saves
            event.accepted = true
        } else if (event.key === Qt.Key_Tab && !isNote) {
            noteEdit.forceActiveFocus()
            noteEdit.cursorPosition = noteEdit.length
            event.accepted = true
        } else if (event.key === Qt.Key_Backtab && isNote) {
            row.editTitle()
            event.accepted = true
        }
    }

    HoverHandler { id: hover }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: 10
        color: row.lifted ? Theme.card
             : (row.editing || row.hovered) ? Theme.fillHover
             : "transparent"
        border.width: row.lifted ? 1 : 0
        border.color: Theme.cardRim
        Behavior on color { ColorAnimation { duration: 120 } }

        // Click anywhere on the row to edit its title.
        TapHandler {
            onTapped: row.editTitle()
        }
    }

    Rectangle {
        anchors.fill: bg
        anchors.margins: -4
        z: -1
        radius: bg.radius + 4
        color: Theme.shadow
        visible: row.lifted
    }

    // Grip: drag it to move the task.
    Item {
        id: grip
        x: 2
        y: 12
        width: 18
        height: 22
        visible: row.reorderable && (row.hovered || row.lifted)

        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: 3
            Repeater {
                model: 6
                Rectangle {
                    width: 3
                    height: 3
                    radius: 1.5
                    color: Theme.textTertiary
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            preventStealing: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: row.gripPressed()
            onPositionChanged: function(mouse) {
                if (pressed) row.gripMoved(mapToItem(null, mouse.x, mouse.y).y)
            }
            onReleased: row.gripReleased()
            onCanceled: row.gripReleased()
        }
    }

    // Tick circle. Ticking a pending task fills it first, then it moves to Completed.
    Rectangle {
        id: tick
        property bool checking: false
        x: 24
        y: 12
        width: 20
        height: 20
        radius: 10
        readonly property bool filled: row.done || tick.checking
        color: tick.filled ? Theme.accent : "transparent"
        border.width: tick.filled ? 0 : 1.5
        border.color: tickMa.containsMouse ? Theme.accent : Theme.textTertiary
        Behavior on color { ColorAnimation { duration: 140 } }

        CFVI {
            anchors.centerIn: parent
            visible: tick.filled
            icon: "notch/check.svg"
            size: 12
            color: Theme.onAccent
        }

        MouseArea {
            id: tickMa
            anchors.fill: parent
            anchors.margins: -5
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (row.done) {
                    TasksState.toggleTask(row.tid)
                } else if (!tick.checking) {
                    tick.checking = true
                    tickTimer.start()
                }
            }
        }

        Timer {
            id: tickTimer
            interval: 380
            onTriggered: {
                tick.checking = false
                TasksState.toggleTask(row.tid)
            }
        }
    }

    Column {
        id: textColumn
        x: tick.x + tick.width + 12
        y: 11
        width: row.width - x - 40
        spacing: 3

        TextEdit {
            id: titleEdit
            width: parent.width
            text: row.title
            wrapMode: TextEdit.Wrap
            font.family: "SF Pro Display"
            font.pixelSize: 15
            color: (row.done || tick.checking) ? Theme.textTertiary : Theme.textPrimary
            selectionColor: Theme.accent
            selectedTextColor: Theme.onAccent
            selectByMouse: true
            Keys.onPressed: function(event) { row.handleKeys(event, false) }
            onActiveFocusChanged: if (!activeFocus) row.commitTitle()
        }

        TextEdit {
            id: noteEdit
            width: parent.width
            visible: row.note !== "" || row.editing
            text: row.note
            wrapMode: TextEdit.Wrap
            font.family: "SF Pro Display"
            font.pixelSize: 13
            color: row.done ? Theme.textTertiary : Theme.textSecondary
            selectionColor: Theme.accent
            selectedTextColor: Theme.onAccent
            selectByMouse: true
            Keys.onPressed: function(event) { row.handleKeys(event, true) }
            onActiveFocusChanged: if (!activeFocus) row.commitNote()

            CFText {
                visible: noteEdit.text === "" && noteEdit.preeditText === ""
                text: "Add a description"
                color: Theme.textTertiary
                font.pixelSize: 13
            }
        }
    }

    // Delete
    Rectangle {
        id: del
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: 9
        width: 26
        height: 26
        radius: 8
        visible: row.hovered || row.editing
        color: delMa.containsMouse ? Theme.fillControlHover : "transparent"

        CFVI {
            anchors.centerIn: parent
            icon: "notch/trash-2.svg"
            size: 15
            color: delMa.containsMouse ? Theme.danger : Theme.textTertiary
        }

        MouseArea {
            id: delMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.removeRequested()
        }
    }

    Rectangle {
        x: textColumn.x
        anchors.bottom: parent.bottom
        width: parent.width - x - 8
        height: 1
        color: Theme.separator
        visible: !row.lifted
    }
}
