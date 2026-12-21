pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// The to-do list, shared by the desktop widget, the notch, Spotlight and the
// To-Do app (todo.qml). A JSON array of { id, text, done, description? } in
// list order, synced to the PC by Syncthing. Edits copy every field of a task,
// so a field one view doesn't know about (description) is never dropped.
Singleton {
    id: root

    reloadableId: "tasksState"

    readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/quickshell"
    readonly property string filePath: root.cacheDir + "/spotlight_todos.json"

    property var tasks: []

    readonly property var pending: root.tasks.filter(function(t) { return !t.done })
    readonly property var done:    root.tasks.filter(function(t) { return t.done })

    function parse(raw) {
        try {
            var data = JSON.parse(raw && raw.trim() !== "" ? raw : "[]")
            root.tasks = Array.isArray(data) ? data : []
        } catch (e) {
            root.tasks = []
        }
    }

    function save() {
        tasksFile.setText(JSON.stringify(root.tasks))
    }

    function indexOf(id) {
        for (var i = 0; i < root.tasks.length; i++) {
            if (root.tasks[i].id === id) return i
        }
        return -1
    }

    // New tasks go first. Returns the new task's id.
    function addTask(text, description) {
        if (!text || text.trim() === "") return -1
        var task = { id: Date.now(), text: text.trim(), done: false }
        if (description && description.trim() !== "") task.description = description.trim()
        var list = root.tasks.slice()
        list.unshift(task)
        root.tasks = list
        root.save()
        return task.id
    }

    // Change some fields of a task: updateTask(id, { text: "…", description: "…" }).
    // An empty description is removed.
    function updateTask(id, changes) {
        var i = root.indexOf(id)
        if (i < 0) return
        var t = Object.assign({}, root.tasks[i], changes)
        if (t.description !== undefined && String(t.description).trim() === "") delete t.description
        if (!t.text || String(t.text).trim() === "") return
        var list = root.tasks.slice()
        list[i] = t
        root.tasks = list
        root.save()
    }

    function toggleTask(id) {
        var i = root.indexOf(id)
        if (i < 0) return
        root.updateTask(id, { done: !root.tasks[i].done })
    }

    function removeTask(id) {
        root.tasks = root.tasks.filter(function(t) { return t.id !== id })
        root.save()
    }

    // Put a removed task back where it was (undo).
    function restoreTask(task, index) {
        if (!task || root.indexOf(task.id) >= 0) return
        var list = root.tasks.slice()
        list.splice(Math.max(0, Math.min(index, list.length)), 0, task)
        root.tasks = list
        root.save()
    }

    // Move a task to position `to` among the tasks with the same done state
    // (what a list of pending or of done tasks shows). Tasks of the other
    // state keep their places in the file.
    function moveTask(id, to) {
        var from = root.indexOf(id)
        if (from < 0) return
        var list = root.tasks.slice()
        var task = list.splice(from, 1)[0]
        var same = list.filter(function(t) { return !!t.done === !!task.done })
        to = Math.max(0, Math.min(to, same.length))
        var at
        if (to < same.length) {
            at = list.indexOf(same[to])
        } else if (same.length > 0) {
            at = list.indexOf(same[same.length - 1]) + 1
        } else {
            at = task.done ? list.length : 0
        }
        list.splice(at, 0, task)
        var changed = false
        for (var i = 0; i < list.length; i++) {
            if (list[i] !== root.tasks[i]) { changed = true; break }
        }
        if (!changed) return
        root.tasks = list
        root.save()
    }

    function clearDone() {
        if (root.done.length === 0) return
        root.tasks = root.tasks.filter(function(t) { return !t.done })
        root.save()
    }

    Process {
        running: true
        command: ["mkdir", "-p", root.cacheDir]
    }

    FileView {
        id: tasksFile
        path: root.filePath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.parse(text())
        onLoadFailed: root.tasks = []
    }
}
