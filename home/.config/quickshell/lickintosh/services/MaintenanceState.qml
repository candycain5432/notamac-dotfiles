pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Updates, caches and upkeep for the island's Maintenance page.
// Updates share tools/dashboard-updates.py and its cache file with the desktop
// dashboard; the rest comes from tools/maintenance.py. A singleton, so clearing
// goes on when the island closes (the password window closes it).
Singleton {
    id: root

    reloadableId: "maintenanceState"

    // Pages on screen: status is only polled while there is one.
    property int watchers: 0
    onWatchersChanged: if (root.watchers > 0) root.refresh()

    property real nowSec: Date.now() / 1000

    // ── Updates ──────────────────────────────────────────────────
    property var updates: ({})
    readonly property bool hasPacman: root.updates.hasPacman !== false
    readonly property int repoCount: root.updates.repo || 0
    readonly property int aurCount: root.updates.aur || 0
    readonly property int updateCount: root.repoCount + root.aurCount
    readonly property bool updatesKnown: root.updates.repo !== undefined && root.updates.repo !== null
    readonly property bool checking: _check.running && !_check.local
    // Kernel, driver and desktop first, then the others.
    readonly property var updateList: {
        var first = {}, a = [], b = []
        var n = root.updates.notable || [], l = root.updates.list || []
        for (var i = 0; i < n.length; i++) first[n[i].name] = true
        for (var j = 0; j < l.length; j++) (first[l[j].name] ? a : b).push(l[j])
        return a.concat(b)
    }

    property real _dbSeen: 0

    function checkUpdates(local) {
        if (_check.running) return
        _check.local = local === true
        _check.command = ["python3", "-I", Quickshell.shellDir + "/tools/dashboard-updates.py"].concat(local ? ["--local"] : [])
        _check.running = true
    }
    function _updatesStale(maxAge) {
        return !root.updates.checkedAt || !root.updates.list || root.nowSec - root.updates.checkedAt > maxAge
    }
    // The `up` command from .zshrc (tmux, survives a closed terminal) when there is one.
    function runUpdate() {
        var helper = root.updates.helper ? root.updates.helper + " -Syu" : "sudo pacman -Syu"
        var plain = helper + "; echo; printf 'Done. Press Enter to close. '; read _"
        Quickshell.execDetached(["kitty", "--title", "System update", "sh", "-c",
            "if command -v zsh >/dev/null && zsh -ic 'whence -w up | grep -q function' 2>/dev/null; then exec zsh -ic up; fi; " + plain])
    }
    // pacman lists them and asks before it removes anything.
    function reviewOrphans() {
        Quickshell.execDetached(["kitty", "--title", "Unused packages", "sh", "-c",
            "echo 'Installed for something else, and nothing needs them now.';"
            + " echo 'Check the list for tools you use yourself (compilers, wget...). To keep one: sudo pacman -D --asexplicit NAME';"
            + " echo; pacman -Qdt; echo; printf 'Remove all of these? Type yes: '; read a;"
            + " if [ \"$a\" = yes ]; then sudo pacman -Rns $(pacman -Qdtq); echo; printf 'Press Enter to close. '; read _; fi"])
    }
    function showFailed() {
        Quickshell.execDetached(["kitty", "--title", "Failed services", "sh", "-c",
            "systemctl --failed --no-pager; systemctl --user --failed --no-pager; echo; printf 'Press Enter to close. '; read _"])
    }

    FileView {
        id: _file
        path: Quickshell.env("HOME") + "/.cache/lickintosh/dashboard-updates.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.updates = JSON.parse(text()) } catch (e) {} }
    }
    Process {
        id: _check
        property bool local: false
        stdout: StdioCollector {
            onStreamFinished: { try { root.updates = JSON.parse(text) } catch (e) {} }
        }
    }

    // ── Caches and upkeep ────────────────────────────────────────
    property var status: ({})
    readonly property bool ready: root.status.caches !== undefined
    readonly property var caches: root.status.caches || []
    // Kdenlive proxies take long to render again, so they are never part of
    // "clear everything": only their own row clears them.
    readonly property var everyday: root.caches.filter(function(c) { return c.id !== "kdenlive" })
    readonly property real everydayBytes: root.everyday.reduce(function(s, c) { return s + c.free }, 0)
    readonly property bool rebootNeeded: root.status.reboot === true

    property var clearing: []          // ids being cleared
    readonly property bool busy: root.clearing.length > 0
    property string message: ""        // result of the last clear
    property bool messageOk: true

    function refresh() {
        root.nowSec = Date.now() / 1000
        if (!_status.running && !root.busy) _status.running = true
        if (root._updatesStale(1800)) root.checkUpdates(false)
    }

    function clear(ids) {
        if (root.busy || ids.length === 0) return
        root.message = ""
        root.clearing = ids
        _clear.command = ["python3", "-I", Quickshell.shellDir + "/tools/maintenance.py", "clear"].concat(ids)
        _clear.running = true
    }
    function clearEveryday() {
        root.clear(root.everyday.filter(function(c) { return c.free > 0 }).map(function(c) { return c.id }))
    }

    function size(bytes) {
        var mb = bytes / 1048576
        if (mb >= 1000) return (mb / 1024).toFixed(1) + " " + I18n.tr("Gio")
        return Math.round(mb) + " " + I18n.tr("Mio")
    }
    function ago(sec) { return root.agoFrom(root.nowSec, sec) }
    function agoFrom(now, sec) {
        if (now - sec < 60) return I18n.tr("à l'instant")
        return I18n.tr("il y a %1").replace("%1", root.shortFrom(now, sec))
    }
    // "5 min", "3 h", "2 d"
    function shortFrom(now, sec) {
        var s = Math.max(0, now - sec)
        return s < 3600 ? Math.floor(s / 60) + " min"
             : s < 86400 ? Math.floor(s / 3600) + " h"
             : Math.floor(s / 86400) + " " + I18n.tr("j")
    }

    function _take(text) {
        try {
            var d = JSON.parse(text)
            root.status = d
            if (d.dbTime && d.dbTime !== root._dbSeen) {
                root._dbSeen = d.dbTime
                root.checkUpdates(true)
            }
            return d
        } catch (e) { return null }
    }

    // The last result, until the first measurement is in.
    FileView {
        path: Quickshell.env("HOME") + "/.cache/lickintosh/maintenance.json"
        onLoaded: { if (!root.ready) { try { root.status = JSON.parse(text()) } catch (e) {} } }
    }
    Process {
        id: _status
        command: ["python3", "-I", Quickshell.shellDir + "/tools/maintenance.py", "status"]
        stdout: StdioCollector { onStreamFinished: if (!root.busy) root._take(text) }
    }

    Process {
        id: _clear
        stdout: StdioCollector { id: _clearOut }
        // Built once both the exit and the last output are in.
        onExited: Qt.callLater(root._cleared)
    }
    function _cleared() {
        var d = root._take(_clearOut.text)
        root.clearing = []
        if (!d) { root.messageOk = false; root.message = I18n.tr("Échec du nettoyage"); return }
        var why = ""
        for (var id in d.errors) {
            var e = d.errors[id]
            why = e.startsWith("busy:") ? I18n.tr("%1 est en cours d'utilisation").replace("%1", e.slice(5))
                : e === "cancelled" ? I18n.tr("Anciens paquets conservés")
                : I18n.tr("Échec du nettoyage")
        }
        root.messageOk = why === ""
        root.message = why === "" ? I18n.tr("%1 libérés").replace("%1", root.size(d.freed))
                     : d.freed >= 1048576 ? I18n.tr("%1 libérés").replace("%1", root.size(d.freed)) + " · " + why : why
        _messageGone.restart()
    }
    Timer { id: _messageGone; interval: 15000; onTriggered: root.message = "" }

    // On screen: once a minute. Otherwise every 3 h, for the dot on the tab.
    Timer {
        interval: 60000
        repeat: true
        running: root.watchers > 0
        onTriggered: root.refresh()
    }
    Timer {
        interval: 90000
        running: true
        repeat: true
        onTriggered: {
            interval = 3 * 3600 * 1000
            if (!GameMode.enabled) root.refresh()
        }
    }
}
