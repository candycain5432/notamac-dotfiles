pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Long-running jobs for the island: system updates, downloads, timelapses,
// Kdenlive renders, and any program that reports itself (tools/jobs.py).
Singleton {
    id: root

    reloadableId: "jobsState"

    property var jobs: []
    property var hidden: ({})      // finished jobs the user closed
    readonly property var shown: root.jobs.filter(function(j) { return !root.hidden[j.id] })
    readonly property var running: root.shown.filter(function(j) { return j.state === "running" || j.state === "waiting" })
    // The one the notch shows: a job that needs an answer, else the newest.
    readonly property var lead: {
        var best = null
        for (var i = 0; i < root.running.length; i++) {
            var j = root.running[i]
            if (!best || (j.state === "waiting") > (best.state === "waiting")
                || (j.state === best.state && j.started > best.started)) best = j
        }
        return best
    }

    signal ended(var job)
    signal needsUser(var job)

    property var _states: ({})
    property bool _primed: false

    Process {
        id: _watch
        running: true
        command: ["python3", "-I", Quickshell.shellDir + "/tools/jobs.py"]
        stdout: SplitParser { onRead: (line) => root._take(line) }
        onExited: _again.start()
    }
    Timer { id: _again; interval: 15000; onTriggered: _watch.running = true }

    function _take(line) {
        var list
        try { list = JSON.parse(line).jobs } catch (e) { return }
        var states = {}, over = [], asking = []
        for (var i = 0; i < list.length; i++) {
            var j = list[i], was = root._states[j.id]
            states[j.id] = j.state
            if (!root._primed) continue
            if ((j.state === "done" || j.state === "failed") && (was === "running" || was === "waiting")) over.push(j)
            if (j.state === "waiting" && was !== "waiting") asking.push(j)
        }
        root._states = states
        root._primed = true
        root.jobs = list
        root.nowSec = Date.now() / 1000
        over.forEach(function(j) { root.ended(j) })
        asking.forEach(function(j) { root.needsUser(j) })
    }

    // Elapsed time, only for jobs that can't say how far they are.
    property real nowSec: Date.now() / 1000
    Timer {
        interval: 1000
        repeat: true
        running: root.running.some(function(j) { return typeof j.progress !== "number" })
        onTriggered: root.nowSec = Date.now() / 1000
    }

    // ── Words and pictures ───────────────────────────────────────
    function icon(j) {
        switch (j.kind) {
        case "update":
        case "install":   return "notch/package.svg"
        case "download":  return "notch/download.svg"
        case "timelapse": return "notch/fast-forward.svg"
        case "render":    return "notch/video.svg"
        default:          return "notch/loader.svg"
        }
    }
    function title(j) {
        if (j.kind === "update") return I18n.tr("Mise à jour du système")
        if (j.kind === "install") return I18n.tr("Installation de paquets")
        return j.title
    }
    function short(j) {      // for the notch's ear
        if (j.state === "waiting") return "!"
        if (typeof j.progress === "number") return Math.round(j.progress * 100) + "%"
        return NotchState.clock(Math.max(0, root.nowSec - j.started) * 1000, true)
    }
    function left(sec) {
        if (sec < 60) return I18n.tr("moins d'une minute")
        var m = Math.round(sec / 60)
        return I18n.tr("Encore %1").replace("%1", m < 60 ? m + " min" : Math.floor(m / 60) + " h " + (m % 60 < 10 ? "0" : "") + m % 60)
    }
    function detail(j) {
        if (j.kind === "update") {
            var of = j.of ? " " + j.n + "/" + j.of : ""
            if (j.state === "done") return I18n.tr("Terminée")
            if (j.state === "failed") return I18n.tr("Échec (code %1)").replace("%1", j.code)
            switch (j.stage) {
            case "password": return I18n.tr("Attend ton mot de passe")
            case "question": return I18n.tr("Attend ta réponse")
            case "total":    return I18n.tr("Téléchargement") + of
            case "checks":   return I18n.tr("Vérification") + of
            case "packages": return I18n.tr("Installe") + of + " · " + j.name
            case "hooks":    return I18n.tr("Finitions") + of
            case "make":     return I18n.tr("Compilation de %1").replace("%1", j.name)
            default:         return I18n.tr("Préparation…")
            }
        }
        if (j.state === "failed") return j.detail !== "" ? j.detail : I18n.tr("Échec")
        var parts = []
        if (j.detail) parts.push(j.detail)
        if (j.state === "running" && typeof j.eta === "number") parts.push(root.left(j.eta))
        else if (j.state === "running" && typeof j.progress !== "number")
            parts.push(NotchState.clock(Math.max(0, root.nowSec - j.started) * 1000, true))
        return parts.join(" · ")
    }

    // ── Actions ──────────────────────────────────────────────────
    function dismiss(id) {
        var h = Object.assign({}, root.hidden)
        h[id] = true
        root.hidden = h
    }
    function clearFinished() {
        var h = Object.assign({}, root.hidden)
        root.shown.forEach(function(j) { if (j.state === "done" || j.state === "failed") h[j.id] = true })
        root.hidden = h
    }
    function canOpen(j) { return j.kind === "update" || (j.state === "done" && j.path !== "") }
    function open(j) {
        if (j.kind === "update")
            Quickshell.execDetached(["kitty", "--title", "System update", "tmux", "attach-session", "-t", "=update"])
        else if (j.path !== "") DesktopFiles.reveal(j.path)
    }
}
