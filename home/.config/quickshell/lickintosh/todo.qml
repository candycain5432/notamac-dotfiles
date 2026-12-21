pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Window
import Quickshell
import qs.components
import qs.services
import qs.ui.todo

// To-Do: the to-do list as an app, the same list as the desktop widget, the
// notch and Spotlight (services/TasksState.qml). Add tasks with an optional
// description, edit them in place, drag them by the grip (or Alt + up/down
// while editing) to reorder, tick them off, delete them (with undo).
// Runs as its own quickshell process: tools/lickintosh-todo opens it, or
// focuses it if it is already open.
FloatingWindow {
    id: root

    visible: true
    title: "To-Do"
    implicitWidth: 460
    implicitHeight: 660
    minimumSize: Qt.size(380, 440)
    color: "transparent"

    // quickshell keeps running with no windows: quit however the window closes.
    onClosed: Qt.quit()

    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.watchFiles = false }
    }
    Component.onCompleted: {
        Quickshell.watchFiles = false
        Theme.applyToCompositor = false
        root.sync()
        addTitle.forceActiveFocus()
    }

    // ── the list, mirrored in models that change row by row, so a save
    //    doesn't reset scrolling, editing or a drag ─────────────────────────

    ListModel { id: pendingModel }
    ListModel { id: doneModel }

    property bool showDone: true
    property bool dragging: false
    property var dragTid: null
    property real dragSceneY: 0
    property int scrollDir: 0

    function rowOf(t) {
        return { tid: t.id, title: String(t.text || ""), note: String(t.description || ""), done: !!t.done }
    }

    function syncModel(model, tasks) {
        var keep = {}
        for (var a = 0; a < tasks.length; a++) keep[tasks[a].id] = true
        for (var i = model.count - 1; i >= 0; i--) {
            if (!keep[model.get(i).tid]) model.remove(i)
        }
        for (var j = 0; j < tasks.length; j++) {
            var row = root.rowOf(tasks[j])
            var k = -1
            for (var m = j; m < model.count; m++) {
                if (model.get(m).tid === row.tid) { k = m; break }
            }
            if (k < 0) {
                model.insert(j, row)
                continue
            }
            if (k !== j) model.move(k, j, 1)
            var cur = model.get(j)
            if (cur.title !== row.title) model.setProperty(j, "title", row.title)
            if (cur.note !== row.note) model.setProperty(j, "note", row.note)
            if (cur.done !== row.done) model.setProperty(j, "done", row.done)
        }
    }

    function sync() {
        if (root.dragging) return
        root.syncModel(pendingModel, TasksState.pending)
        root.syncModel(doneModel, TasksState.done)
    }

    Connections {
        target: TasksState
        function onTasksChanged() { root.sync() }
    }

    function indexIn(model, tid) {
        for (var i = 0; i < model.count; i++) {
            if (model.get(i).tid === tid) return i
        }
        return -1
    }

    // ── adding ───────────────────────────────────────────────────────────────

    function add() {
        var id = TasksState.addTask(addTitle.text, addNote.text)
        if (id === -1) return
        addTitle.text = ""
        addNote.text = ""
        addTitle.forceActiveFocus()
        list.positionViewAtBeginning()
    }

    // ── reordering by dragging the grip ──────────────────────────────────────

    function dragStart(tid) {
        root.dragging = true
        root.dragTid = tid
        root.idle()
    }

    function dragMove(sceneY) {
        root.dragSceneY = sceneY
        var inList = list.mapFromItem(null, 0, sceneY).y
        root.scrollDir = inList < 36 ? -1 : inList > list.height - 36 ? 1 : 0
        root.reorderAt(list.contentItem.mapFromItem(null, 0, sceneY).y)
    }

    // Move the dragged row into the slot under y once the mouse is past the
    // middle of the row there (so rows of different heights don't flip back).
    function reorderAt(y) {
        var cur = root.indexIn(pendingModel, root.dragTid)
        var target = list.indexAt(list.width / 2, y)
        if (cur < 0 || target < 0 || target === cur) return
        var item = list.itemAtIndex(target)
        if (!item) return
        var middle = item.y + item.height / 2
        if ((target > cur && y > middle) || (target < cur && y < middle))
            pendingModel.move(cur, target, 1)
    }

    function dragEnd() {
        if (!root.dragging) return
        var tid = root.dragTid
        var to = root.indexIn(pendingModel, tid)
        root.dragging = false
        root.dragTid = null
        root.scrollDir = 0
        if (to >= 0) TasksState.moveTask(tid, to)
        root.sync()
    }

    Timer {
        interval: 16
        repeat: true
        running: root.dragging && root.scrollDir !== 0
        onTriggered: {
            var max = Math.max(0, list.contentHeight - list.height)
            list.contentY = Math.max(0, Math.min(max, list.contentY + root.scrollDir * 9))
            root.reorderAt(list.contentItem.mapFromItem(null, 0, root.dragSceneY).y)
        }
    }

    function moveBy(tid, by) {
        var i = root.indexIn(pendingModel, tid)
        if (i < 0) return
        var to = Math.max(0, Math.min(pendingModel.count - 1, i + by))
        if (to === i) return
        TasksState.moveTask(tid, to)
        list.positionViewAtIndex(to, ListView.Contain)
    }

    // ── deleting, with undo ──────────────────────────────────────────────────

    property var undoTask: null
    property int undoIndex: -1

    function remove(tid) {
        var i = TasksState.indexOf(tid)
        if (i < 0) return
        root.undoTask = TasksState.tasks[i]
        root.undoIndex = i
        TasksState.removeTask(tid)
        undoTimer.restart()
    }

    function undo() {
        if (root.undoTask) TasksState.restoreTask(root.undoTask, root.undoIndex)
        root.undoTask = null
        undoTimer.stop()
    }

    Timer {
        id: undoTimer
        interval: 6000
        onTriggered: root.undoTask = null
    }

    property bool confirmClear: false
    Timer {
        id: clearTimer
        interval: 3000
        onTriggered: root.confirmClear = false
    }

    // Take focus away from text fields (saves what is being edited).
    function idle() {
        sink.forceActiveFocus()
    }

    Shortcut {
        sequence: "Ctrl+N"
        onActivated: addTitle.forceActiveFocus()
    }
    Shortcut {
        sequences: ["Ctrl+W", "Ctrl+Q"]
        onActivated: Qt.quit()
    }

    // ── the window ───────────────────────────────────────────────────────────

    Rectangle {
        id: card
        anchors.fill: parent
        color: Theme.window
        clip: true

        Item {
            id: sink
            focus: true
        }

        // Clicking empty space ends editing. Under everything else, so a click
        // on a row or a field never gets here.
        MouseArea {
            anchors.fill: parent
            onClicked: root.idle()
        }

        WindowControls {
            id: controls
            x: 18
            y: 16
            width: parent.width - 36
            window: root
            onCloseRequested: Qt.quit()
        }

        CFText {
            id: heading
            x: 24
            y: 50
            text: "To-Do"
            color: Theme.accent
            font.pixelSize: 28
            font.weight: Font.Bold
        }

        CFText {
            anchors.right: parent.right
            anchors.rightMargin: 26
            anchors.baseline: heading.baseline
            text: pendingModel.count === 0 ? "Nothing left" : pendingModel.count + " to do"
            color: Theme.textSecondary
            font.pixelSize: 14
        }

        // New task: title, and a description line that opens once you type.
        Rectangle {
            id: addBox
            readonly property bool open: addTitle.text !== "" || addNote.text !== "" || addNote.activeFocus
            x: 16
            y: heading.y + heading.height + 12
            width: parent.width - 32
            height: addBox.open ? addTitle.height + addNote.height + 28 : addTitle.height + 22
            radius: 12
            color: Theme.fillControl
            border.width: 1
            border.color: (addTitle.activeFocus || addNote.activeFocus) ? Theme.accent : Theme.controlRim
            clip: true
            Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            CFVI {
                x: 13
                y: 13
                icon: "notch/plus.svg"
                size: 17
                color: Theme.accent
            }

            TextInput {
                id: addTitle
                x: 40
                y: 11
                width: parent.width - x - 14
                font.family: "SF Pro Display"
                font.pixelSize: 15
                color: Theme.textPrimary
                selectionColor: Theme.accent
                selectedTextColor: Theme.onAccent
                selectByMouse: true
                clip: true
                onAccepted: root.add()
                Keys.onTabPressed: addNote.forceActiveFocus()
                Keys.onEscapePressed: { addTitle.text = ""; addNote.text = ""; root.idle() }

                CFText {
                    visible: addTitle.text === "" && addTitle.preeditText === ""
                    text: "New to-do"
                    color: Theme.textTertiary
                    font.pixelSize: 15
                }
            }

            TextEdit {
                id: addNote
                x: 40
                y: addTitle.y + addTitle.height + 6
                width: parent.width - x - 14
                visible: addBox.open
                wrapMode: TextEdit.Wrap
                font.family: "SF Pro Display"
                font.pixelSize: 13
                color: Theme.textSecondary
                selectionColor: Theme.accent
                selectedTextColor: Theme.onAccent
                selectByMouse: true
                Keys.onPressed: function(event) {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        root.add()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Backtab) {
                        addTitle.forceActiveFocus()
                        event.accepted = true
                    } else if (event.key === Qt.Key_Escape) {
                        addTitle.text = ""
                        addNote.text = ""
                        root.idle()
                        event.accepted = true
                    }
                }

                CFText {
                    visible: addNote.text === "" && addNote.preeditText === ""
                    text: "Description (optional)"
                    color: Theme.textTertiary
                    font.pixelSize: 13
                }
            }
        }

        ListView {
            id: list
            x: 12
            y: addBox.y + addBox.height + 10
            width: parent.width - 24
            height: parent.height - y - 8
            clip: true
            spacing: 2
            interactive: !root.dragging
            boundsBehavior: Flickable.StopAtBounds
            model: pendingModel
            cacheBuffer: 2000

            // Only moves animate: rows sliding while a row changes height (a
            // description added) end up in the wrong place.
            move: Transition { NumberAnimation { property: "y"; duration: 170; easing.type: Easing.OutCubic } }
            moveDisplaced: Transition { NumberAnimation { property: "y"; duration: 170; easing.type: Easing.OutCubic } }
            add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160 } }

            delegate: TaskRow {
                width: list.width
                reorderable: pendingModel.count > 1
                lifted: root.dragging && root.dragTid === tid
                onGripPressed: root.dragStart(tid)
                onGripMoved: function(sceneY) { root.dragMove(sceneY) }
                onGripReleased: root.dragEnd()
                onRemoveRequested: root.remove(tid)
                onMoveRequested: function(by) { root.moveBy(tid, by) }
                onEditingFinished: root.idle()
            }

            header: Item {
                width: list.width
                height: pendingModel.count === 0 ? 96 : 0
                visible: pendingModel.count === 0

                Column {
                    anchors.centerIn: parent
                    spacing: 6
                    CFVI {
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: "notch/check-circle.svg"
                        size: 26
                        color: Theme.textTertiary
                    }
                    CFText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: doneModel.count > 0 ? "All done" : "No to-dos yet"
                        color: Theme.textSecondary
                        font.pixelSize: 14
                    }
                }
            }

            footer: Column {
                width: list.width
                topPadding: 14
                bottomPadding: 60

                Item {
                    width: parent.width
                    height: 30
                    visible: doneModel.count > 0

                    Row {
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        CFVI {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "notch/chevron-down.svg"
                            size: 14
                            color: Theme.textSecondary
                            rotation: root.showDone ? 0 : -90
                            Behavior on rotation { NumberAnimation { duration: 140 } }
                        }
                        CFText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Completed"
                            color: Theme.textSecondary
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        CFText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: doneModel.count
                            color: Theme.textTertiary
                            font.pixelSize: 13
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.rightMargin: clearBtn.width + 12
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.showDone = !root.showDone
                    }

                    Rectangle {
                        id: clearBtn
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: clearText.implicitWidth + 18
                        height: 24
                        radius: 7
                        color: clearMa.containsMouse ? Theme.fillControlHover : "transparent"

                        CFText {
                            id: clearText
                            anchors.centerIn: parent
                            text: root.confirmClear ? "Clear all " + doneModel.count + "?" : "Clear"
                            color: root.confirmClear ? Theme.danger : Theme.accent
                            font.pixelSize: 13
                        }

                        MouseArea {
                            id: clearMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.confirmClear) {
                                    root.confirmClear = false
                                    clearTimer.stop()
                                    TasksState.clearDone()
                                } else {
                                    root.confirmClear = true
                                    clearTimer.restart()
                                }
                            }
                        }
                    }
                }

                Repeater {
                    model: root.showDone ? doneModel : 0
                    delegate: TaskRow {
                        width: list.width
                        onRemoveRequested: root.remove(tid)
                        onEditingFinished: root.idle()
                    }
                }
            }
        }

        // Scroll position, while scrolling.
        Rectangle {
            x: list.x + list.width + 2
            y: list.y + list.visibleArea.yPosition * list.height
            width: 4
            height: list.visibleArea.heightRatio * list.height
            radius: 2
            color: Theme.scrollbar
            visible: list.contentHeight > list.height
            opacity: list.moving || root.dragging ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 300 } }
        }

        // "Deleted … Undo"
        Rectangle {
            id: undoBar
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.undoTask ? parent.height - height - 16 : parent.height + 10
            width: Math.min(parent.width - 32, undoRow.implicitWidth + 28)
            height: 40
            radius: 12
            color: Theme.card
            border.width: 1
            border.color: Theme.cardRim
            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            Row {
                id: undoRow
                anchors.centerIn: parent
                spacing: 14

                CFText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, undoBar.parent.width - 150)
                    elide: Text.ElideRight
                    text: root.undoTask ? "Deleted “" + root.undoTask.text + "”" : ""
                    color: Theme.textPrimary
                    font.pixelSize: 13
                }
                CFText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Undo"
                    color: Theme.accent
                    font.pixelSize: 13
                    font.weight: Font.DemiBold

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.undo()
                    }
                }
            }
        }
    }
}
