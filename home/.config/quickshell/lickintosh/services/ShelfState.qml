pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// The island's file shelf: drop files on the notch, drag them out elsewhere.
// It only remembers where things are; files are never moved, copied or deleted.
Singleton {
    id: root

    reloadableId: "shelfState"

    // { path, name, type: "file"|"dir"|"missing"|"link", size } (a link's path is its URL)
    property var items: []
    property var thumbs: ({})       // video path → picture
    property bool dragging: false   // something is being dragged out
    property bool draggingAway: false   // and it is well under way
    signal dragEnded()

    readonly property string _dir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/lickintosh"
    readonly property string _thumbDir: Quickshell.env("HOME") + "/.cache/lickintosh/shelf"

    // ── Paths and URLs ───────────────────────────────────────────
    function pathOf(url) {
        var s = String(url).replace(/^file:\/\/[^\/]*/, "")
        try { return decodeURIComponent(s) } catch (e) { return s }
    }
    function urlOf(item) {
        if (item.type === "link") return item.path
        return "file://" + item.path.split("/").map(encodeURIComponent).join("/")
    }
    function isVideo(name) { return /\.(mp4|m4v|mov|mkv|webm|avi|mts|m2ts|ts|wmv|flv|3gp|mpe?g|lrv|insv|mxf|ogv)$/i.test(name) }

    function dragData(list) {
        return {
            "text/uri-list": list.map(root.urlOf).join("\r\n") + "\r\n",
            "text/plain": list.map(function(i) { return i.path }).join("\n")
        }
    }
    readonly property var draggable: root.items.filter(function(i) { return i.type !== "missing" })

    // ── Changing it ──────────────────────────────────────────────
    function add(urls) {
        var list = root.items.slice()
        for (var i = urls.length - 1; i >= 0; i--) {
            var u = String(urls[i]), item
            if (/^file:\/\//.test(u) || u.charAt(0) === "/") {
                var p = root.pathOf(u).replace(/(.)\/+$/, "$1")
                item = { path: p, name: p.slice(p.lastIndexOf("/") + 1) || p, type: "file", size: 0 }
            } else if (/^https?:\/\//.test(u)) {
                item = { path: u, name: u.replace(/^https?:\/\/(www\.)?/, "").replace(/\/$/, ""), type: "link", size: 0 }
            } else continue
            // Dropping something again brings it to the front.
            list = list.filter(function(x) { return x.path !== item.path })
            list.unshift(item)
        }
        root.items = list
        root._save()
        root.inspect()
    }
    function remove(path) {
        root.items = root.items.filter(function(i) { return i.path !== path })
        root._save()
    }
    function clear() {
        root.items = []
        root.thumbs = ({})
        root._save()
        Quickshell.execDetached(["sh", "-c", "rm -f -- \"$1\"/*.jpg", "sh", root._thumbDir])
    }
    function open(item) { Quickshell.execDetached(["xdg-open", item.path]) }
    function copy() {
        Quickshell.execDetached(["sh", "-c", "printf %s \"$1\" | wl-copy --type text/uri-list", "sh",
                                 root.draggable.map(root.urlOf).join("\r\n") + "\r\n"])
    }

    function _save() {
        _file.setText(JSON.stringify(root.items.map(function(i) { return { path: i.path, name: i.name, type: i.type, size: i.size } })))
    }

    FileView {
        id: _file
        path: root._dir + "/shelf.json"
        printErrors: false
        atomicWrites: true
        onLoaded: {
            if (root.items.length > 0) return
            try {
                var d = JSON.parse(text())
                if (Array.isArray(d)) root.items = d.filter(function(i) { return i && typeof i.path === "string" && typeof i.name === "string" })
            } catch (e) {}
        }
    }

    // ── Dragging out ─────────────────────────────────────────────
    // Qt frees what is being dragged along with the item the drag started from,
    // and the app it lands in may still be reading it after the drop. A tile goes
    // away when the notch closes, and that crashed the shell, so every drag
    // starts from this item, which stays.
    property var _items: []
    property var _source: null
    property Item _carrier: Item {
        id: carrier
        Drag.dragType: Drag.Automatic
        // Copy only: whoever takes the file must not move the original away.
        Drag.supportedActions: Qt.CopyAction
        Drag.proposedAction: Qt.CopyAction
        Drag.mimeData: root.dragData(root._items)
        Drag.hotSpot.x: 28
        Drag.hotSpot.y: 28
        // The action this reports is not reliable, so it isn't passed on.
        Drag.onDragStarted: _away.start()
        Drag.onDragFinished: {
            _away.stop()
            root.dragging = false
            root.dragEnded()
            root.draggingAway = false
        }
    }
    function dragPicture(url) { carrier.Drag.imageSource = url }
    // `handler`: the DragHandler that noticed it. The drag runs until the drop,
    // so not from inside that handler.
    function dragOut(list, handler) {
        if (root.dragging || list.length === 0) return
        root._items = list
        root._source = handler
        root.dragging = true
        _go.start()
    }
    Timer {
        id: _go
        interval: 1
        onTriggered: {
            if (root._source && root._source.active) carrier.Drag.active = true
            else root.dragging = false      // let go already
        }
    }

    // Letting go of the focus grab makes Hyprland send a button release, which
    // would end the drag if it came first.
    Timer { id: _away; interval: 60; onTriggered: root.draggingAway = true }

    // ── What is still there, how big it is, and pictures of videos ─
    function inspect() {
        if (_look.running) { _look.again = true; return }
        _look.paths = root.items.filter(function(i) { return i.type !== "link" }).map(function(i) { return i.path })
        if (_look.paths.length > 0) _look.running = true
    }
    Process {
        id: _look
        property var paths: []
        property bool again: false
        command: ["sh", "-c", "for p; do if [ -d \"$p\" ]; then echo dir 0; elif [ -e \"$p\" ]; then echo file $(stat -L -c %s -- \"$p\"); else echo missing 0; fi; done", "sh"].concat(paths)
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n"), info = {}
                for (var i = 0; i < _look.paths.length && i < lines.length; i++) {
                    var w = lines[i].split(" ")
                    info[_look.paths[i]] = { type: w[0], size: Number(w[1]) || 0 }
                }
                var changed = false
                var list = root.items.map(function(it) {
                    var n = info[it.path]
                    if (!n || (n.type === it.type && n.size === it.size)) return it
                    changed = true
                    return Object.assign({}, it, n)
                })
                if (changed) { root.items = list; root._save() }
                root._picture()
            }
        }
        onExited: if (again) { again = false; root.inspect() }
    }

    function _picture() {
        if (_thumb.running) return
        var need = root.items.filter(function(i) { return i.type === "file" && root.isVideo(i.name) && root.thumbs[i.path] === undefined })
        if (need.length === 0) return
        _thumb.path = need[0].path
        _thumb.out = root._thumbDir + "/" + Qt.md5(need[0].path) + ".jpg"
        _thumb.running = true
    }
    Process {
        id: _thumb
        property string path: ""
        property string out: ""
        command: ["sh", "-c", "[ \"$2\" -nt \"$1\" ] || { mkdir -p \"${2%/*}\" && nice ffmpegthumbnailer -i \"$1\" -o \"$2\" -s 160 -c jpeg; } >/dev/null 2>&1; [ -s \"$2\" ]", "sh", path, out]
        onExited: (code) => {
            var t = Object.assign({}, root.thumbs)
            t[_thumb.path] = code === 0 ? "file://" + _thumb.out : ""
            root.thumbs = t
            Qt.callLater(root._picture)
        }
    }
}
