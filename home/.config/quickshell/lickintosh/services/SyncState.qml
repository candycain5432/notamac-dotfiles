pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Dotfiles repo and Syncthing for the island's Sync page (tools/sync.py).
// Saving and getting changes run detached: new shell files reload the shell,
// and the job has to outlive that. Its result comes back through a file.
Singleton {
    id: root

    reloadableId: "syncState"

    property int watchers: 0
    onWatchersChanged: if (root.watchers > 0) root.refresh()

    property real nowSec: Date.now() / 1000
    property var data: ({})
    readonly property bool ready: root.data.repo !== undefined

    // ── Dotfiles ─────────────────────────────────────────────────
    readonly property var repo: root.data.repo || null
    readonly property int toSave: root.repo ? root.repo.count : 0
    readonly property int toPush: root.repo ? root.repo.ahead : 0
    readonly property int toGet: root.repo ? root.repo.behind : 0
    readonly property bool offline: root.data.offline === true
    readonly property bool checking: _fetch.running

    // ── Syncthing ────────────────────────────────────────────────
    readonly property var sync: root.data.sync || null
    readonly property int conflicts: root.sync ? root.sync.folders.reduce(function(n, f) { return n + f.conflicts }, 0) : 0

    // Something here wants a look: the dot on the tab.
    readonly property bool attention: root.toGet > 0 || root.conflicts > 0 || (root.repo !== null && root.repo.unfinished === true)

    signal newChanges(int count)
    property string _told: ""

    function refresh() {
        root.nowSec = Date.now() / 1000
        if (_fetch.running) return
        if (root.repo && root.nowSec - root.repo.fetchedAt > 300) root.fetch()
        else if (!_status.running) _status.running = true
    }
    function fetch() {
        if (!_fetch.running) _fetch.running = true
    }

    function _take(text) {
        try { root.data = JSON.parse(text) } catch (e) { return }
        root.nowSec = Date.now() / 1000
        var id = root.toGet > 0 ? root.repo.incomingId : ""
        if (id !== "" && id !== root._told && !root.busy) root.newChanges(root.toGet)
        root._told = id
    }

    Process {
        id: _status
        command: ["python3", "-I", Quickshell.shellDir + "/tools/sync.py", "status"]
        stdout: StdioCollector { onStreamFinished: root._take(text) }
    }
    Process {
        id: _fetch
        command: ["python3", "-I", Quickshell.shellDir + "/tools/sync.py", "fetch"]
        stdout: StdioCollector { onStreamFinished: root._take(text) }
    }

    // On screen: what changed here every 20 s, what's on GitHub every 5 min.
    // Otherwise GitHub every 30 min, to tell when the other machine saved.
    Timer { interval: 20000; repeat: true; running: root.watchers > 0; onTriggered: root.refresh() }
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            interval = 30 * 60000
            if (!GameMode.enabled) root.fetch()
        }
    }

    // ── Save, get ────────────────────────────────────────────────
    property var report: ({})
    readonly property bool busy: root.report.running === true
    property real _since: 0

    function start(action) {
        if (root.busy) return
        root._since = Date.now() / 1000
        root.report = { running: true, action: action, step: "get" }
        Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/tools/sync.py", action])
        _poll.restart()
    }
    function dismiss() { root.report = ({}) }

    FileView {
        id: _file
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/lickintosh-sync.json"
        printErrors: false
        onLoaded: {
            var r
            try { r = JSON.parse(text()) } catch (e) { return }
            // Older than what was just started, or a run that's long over.
            if (r.at < root._since - 1 || Date.now() / 1000 - r.at > 90) {
                if (root.busy && Date.now() / 1000 - root._since > 150)
                    root.report = { running: false, ok: false, why: "failed", files: [] }
                return
            }
            var was = root.busy
            root.report = r
            if (r.running) _poll.restart()
            else {
                _poll.stop()
                if (r.ok) _fade.restart()
                if (was) _status.running = true
            }
        }
    }
    Timer { id: _poll; interval: 500; repeat: true; onTriggered: _file.reload() }
    Timer { id: _fade; interval: 20000; onTriggered: if (root.report.ok) root.dismiss() }

    // What to say about the last run.
    readonly property string message: {
        var r = root.report
        if (r.running) return r.step === "save" ? I18n.tr("Enregistrement…") : I18n.tr("Récupération…")
        if (r.ok === undefined) return ""
        if (r.ok) {
            if (r.got > 0 && r.saved > 0) return I18n.tr("Récupéré et enregistré")
            if (r.got > 0) return I18n.tr("Modifications récupérées")
            return r.action === "save" ? I18n.tr("Enregistré sur GitHub") : I18n.tr("Déjà à jour")
        }
        switch (r.why) {
        case "clash":      return I18n.tr("Les deux ordinateurs ont modifié les mêmes lignes de %1. Rien n'a été touché.").replace("%1", (r.files || []).slice(0, 3).join(", "))
        case "offline":    return I18n.tr("GitHub est injoignable. Rien n'a changé.")
        case "secret":     return I18n.tr("Une clé ou un mot de passe semble s'y trouver, et ce dépôt est public. Rien n'a été envoyé.")
        case "big":        return I18n.tr("Un fichier est trop gros pour GitHub.")
        case "push":       return I18n.tr("Enregistré ici, mais pas encore sur GitHub. Réessaie.")
        case "unfinished": return I18n.tr("Une fusion attend d'être terminée dans un terminal.")
        default:           return I18n.tr("Ça n'a pas marché.") + (r.detail ? " " + String(r.detail).split("\n").pop().slice(0, 110) : "")
        }
    }

    function openTerminal() {
        Quickshell.execDetached(["kitty", "--title", "Dotfiles", "--directory", Quickshell.env("HOME") + "/.dotfiles",
                                 "sh", "-c", "git status; exec \"${SHELL:-sh}\""])
    }
    function ssh(host) {
        Quickshell.execDetached(["kitty", "--title", host, "ssh", host])
    }
    function startSyncthing() {
        Quickshell.execDetached(["systemctl", "--user", "start", "syncthing.service"])
        _soon.restart()
    }
    Timer { id: _soon; interval: 4000; onTriggered: root.refresh() }
}
