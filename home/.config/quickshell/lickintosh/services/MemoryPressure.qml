pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// How full memory is, for the top bar's memory indicator, plus earlyoom's
// rescues (it closes one app when memory runs out). Local patch:
// ~/.local/share/lickintosh/local-patches/memory-widget.patch
Singleton {
    id: root

    reloadableId: "memoryPressure"

    property real totalKb:     0
    property real availKb:     0
    property real swapTotalKb: 0
    property real swapFreeKb:  0
    property real psiSome10:   0     // % of the last 10 s something waited for memory

    readonly property real usedKb:       Math.max(0, totalKb - availKb)
    readonly property real usedFraction: totalKb > 0 ? usedKb / totalKb : 0
    readonly property real swapUsedKb:   Math.max(0, swapTotalKb - swapFreeKb)
    readonly property real swapFraction: swapTotalKb > 0 ? swapUsedKb / swapTotalKb : 0

    // 0 = fine, 1 = getting full, 2 = almost out (earlyoom acts at 6 % free)
    readonly property int level: {
        if (totalKb <= 0) return 0
        var avail = availKb / totalKb
        if (avail < 0.10 || psiSome10 >= 30) return 2
        if (avail < 0.20 || psiSome10 >= 10) return 1
        return 0
    }

    // Biggest processes, only polled while someone shows them.
    property var topProcs: []
    property int procWatchers: 0

    // Last time earlyoom closed something: { time: Date, name, kb }
    property var lastRescue: null
    property string earlyoomState: "unknown"

    readonly property real _startedAt: Date.now()

    readonly property var _names: ({
        "zen-bin": "Zen", "Isolated Web Co": "Zen tab", "Web Content": "Zen tab",
        "WebExtensions": "Zen extensions", "RDD Process": "Zen video decoder",
        "Privileged Cont": "Zen (internal pages)", "Utility Process": "Zen helper",
        "qs": "Desktop shell", "quickshell": "Desktop shell", "Hyprland": "Hyprland",
        "Xwayland": "Xwayland", "kitty": "Kitty", "claude": "Claude Code", "node": "Node.js",
        "kicad": "KiCad", "eeschema": "KiCad schematic", "pcbnew": "KiCad PCB",
        "obsidian": "Obsidian", "gimp": "GIMP", "inkscape": "Inkscape", "soffice.bin": "LibreOffice",
        "nautilus": "Files", "thunar": "Files", "mpv": "mpv", "syncthing": "Syncthing"
    })
    // Never offered a Quit button: the desktop itself, or where work could be lost.
    readonly property var _protected: ["Hyprland", "qs", "quickshell", "Xwayland", "kitty", "claude",
        "systemd", "pipewire", "pipewire-pulse", "wireplumber", "dbus-broker", "dbus-broker-lau",
        "gnome-keyring-d", "greetd", "agreety", "NetworkManager", "wpa_supplicant", "tiny-dfr",
        "earlyoom", "Xorg", "zsh", "bash", "sshd"]

    function friendlyName(comm) {
        return _names[comm] !== undefined ? _names[comm] : comm
    }
    function isTab(comm) {
        return comm === "Isolated Web Co" || comm === "Web Content"
    }
    function formatSize(kb) {
        if (kb >= 1024 * 1000) return (kb / 1048576).toFixed(1) + " GB"
        return Math.round(kb / 1024) + " MB"
    }

    // Close a process the way its window's close button would (SIGTERM).
    function quit(pid) {
        Quickshell.execDetached(["kill", "-TERM", String(pid)])
        _refreshSoon.restart()
    }

    function refreshNow() {
        if (!_memProc.running) _memProc.running = true
        if (!_topProc.running) _topProc.running = true
        if (!_stateProc.running) _stateProc.running = true
    }

    Timer {
        id: _refreshSoon
        interval: 800
        onTriggered: root.refreshNow()
    }

    Process {
        id: _memProc
        command: ["cat", "/proc/meminfo", "/proc/pressure/memory"]
        stdout: StdioCollector { onStreamFinished: root._parseMem(text) }
    }

    function _parseMem(text) {
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
            var l = lines[i]
            var m = l.match(/^(MemTotal|MemAvailable|SwapTotal|SwapFree):\s+(\d+)/)
            if (m) {
                var v = Number(m[2])
                if (m[1] === "MemTotal") root.totalKb = v
                else if (m[1] === "MemAvailable") root.availKb = v
                else if (m[1] === "SwapTotal") root.swapTotalKb = v
                else root.swapFreeKb = v
                continue
            }
            var p = l.match(/^some avg10=([\d.]+)/)
            if (p) root.psiSome10 = Number(p[1])
        }
    }

    Process {
        id: _topProc
        command: ["ps", "-eo", "pid=,rss=,comm=", "--sort=-rss"]
        stdout: StdioCollector { onStreamFinished: root._parseTop(text) }
    }

    function _parseTop(text) {
        var out = []
        var lines = text.split("\n")
        for (var i = 0; i < lines.length && out.length < 7; i++) {
            var m = lines[i].match(/^\s*(\d+)\s+(\d+)\s+(.+?)\s*$/)
            if (!m || Number(m[2]) <= 0) continue
            var comm = m[3]
            var action = ""
            if (root.isTab(comm)) action = "Close tab"
            else if (root._protected.indexOf(comm) < 0 && !comm.startsWith("systemd")) action = "Quit"
            out.push({ pid: Number(m[1]), kb: Number(m[2]), comm: comm,
                       label: root.friendlyName(comm), action: action })
        }
        root.topProcs = out
    }

    Process {
        id: _stateProc
        command: ["systemctl", "is-active", "earlyoom"]
        stdout: StdioCollector { onStreamFinished: root.earlyoomState = text.trim() || "unknown" }
    }

    // Follow earlyoom's log: remember (and tell about) each rescue.
    Process {
        id: _earlyoomFollow
        running: true
        command: ["journalctl", "-f", "-n", "50", "-o", "short-unix", "-u", "earlyoom", "--no-pager"]
        stdout: SplitParser { onRead: (line) => root._earlyoomLine(line) }
        onExited: _followAgain.start()
    }
    Timer {
        id: _followAgain
        interval: 60000
        onTriggered: _earlyoomFollow.running = true
    }

    function _earlyoomLine(line) {
        var m = line.match(/^(\d+)(?:\.\d+)?\s.*sending (SIG\w+) to process (\d+) uid \d+ "([^"]+)".*?VmRSS (\d+) MiB/)
        if (!m) return
        var when = new Date(Number(m[1]) * 1000)
        var name = m[4]
        var kb = Number(m[5]) * 1024
        // SIGKILL follows a SIGTERM that didn't work: same rescue.
        if (root.lastRescue && Math.abs(when - root.lastRescue.time) < 10000 && root.lastRescue.name === name) return
        root.lastRescue = { time: when, name: name, kb: kb }
        if (when.getTime() < root._startedAt - 5000) return   // from before the shell started: no popup
        var what = root.isTab(name) ? "a Zen tab" : root.friendlyName(name)
        var body = root.isTab(name)
            ? "Closed " + what + " (" + root.formatSize(kb) + ") so everything else keeps running. It shows as crashed in Zen: reload it when you need it."
            : "Closed " + what + " (" + root.formatSize(kb) + ") so everything else keeps running."
        Quickshell.execDetached(["notify-send", "-a", "Memory", "-i", "dialog-warning",
                                 "Memory was running out", body])
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!_memProc.running) _memProc.running = true
            if (root.procWatchers > 0 && !_topProc.running) _topProc.running = true
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!_stateProc.running) _stateProc.running = true
    }
}
