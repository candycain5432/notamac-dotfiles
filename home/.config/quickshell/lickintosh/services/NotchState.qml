pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.services

// State of the Dynamic Island (the notch in the middle of the top bar).
//   idle      the small notch; live activities show in its "ears"
//   peek      pointer resting on it, or an alert: details with controls
//   expanded  clicked open: Now Playing, to-do, timers, system
Singleton {
    id: root

    reloadableId: "notchState"

    // Free width between the menus and the status icons (set by TopBar).
    property real topbarZoneWidth: 220

    // ── Open state ───────────────────────────────────────────────
    property bool expanded: false
    property bool hoverPeek: false
    // Expanded panel: 0 overview, 1 system, 2 maintenance, 3 sync,
    // 4 shelf and jobs. Timers card tab: 0 timer, 1 focus, 2 stopwatch.
    property int page: 0
    property int timerTab: 0

    readonly property bool alerting: root._urgent.length > 0 || root.alarmFiring || root.timerFiring
    readonly property string visualState: root.expanded ? "expanded"
                                        : (root.hoverPeek || root.alerting) ? "peek" : "idle"
    readonly property bool hovered: root.visualState !== "idle"
    // The focus grab would keep a drag inside the notch: none while one goes on.
    readonly property bool grabbing: root.expanded && !root.dropping && !ShelfState.draggingAway

    function setHovered(on) { root.hoverPeek = on }
    function toggleExpanded() { if (root.expanded) root.close(); else root.open() }
    function open() {
        if (root.timerActive) root.timerTab = 0
        else if (root.pomodoroActive) root.timerTab = 1
        else if (root.stopwatchActive) root.timerTab = 2
        // Opened from a job or a sync alert: show that.
        if (root.primaryKind.indexOf("job") === 0) root.page = 4
        else if (root.primaryKind === "sync") root.page = 3
        root.expanded = true
    }
    function openPage(n) { root.page = n; root.expanded = true }
    function close() {
        root.expanded = false
        root.hoverPeek = false
        root._openedByDrop = false
    }

    // ── Files dragged over the island, or out of its shelf ───────
    property bool dropping: false      // files from elsewhere are over it
    property bool _openedByDrop: false
    property bool _cameHome: false

    function dropEntered() {
        _dropClose.stop()
        root.dropping = !ShelfState.dragging
        if (root.expanded) root.page = 4
        else _dropOpen.restart()
    }
    function dropLeft() {
        _dropOpen.stop()
        root.dropping = false
        // Out of the way of whatever is under it.
        if (root._openedByDrop || ShelfState.dragging) _dropClose.restart()
    }
    function dropped(urls) {
        _dropOpen.stop()
        _dropClose.stop()
        root.dropping = false
        root._openedByDrop = false
        // Something from the shelf put back: nothing changes.
        if (ShelfState.dragging) { root._cameHome = true; return }
        if (urls.length > 0) ShelfState.add(urls)
        root.openPage(4)
    }
    Connections {
        target: ShelfState
        function onDragEnded() {
            if (!root._cameHome) root.close()
            root._cameHome = false
        }
    }
    Timer { id: _dropOpen;  interval: 160; onTriggered: { root._openedByDrop = true; root.openPage(4) } }
    Timer { id: _dropClose; interval: 500; onTriggered: root.close() }

    // Alerts that arrive at shell start (devices already connected, Focus
    // restored from the config) are not news: wait a moment before alerting.
    property bool _armed: false
    Timer { interval: 4000; running: true; onTriggered: root._armed = true }

    // ── Battery ──────────────────────────────────────────────────
    readonly property var  _battery: UPower.displayDevice
    readonly property bool hasBattery: root._battery !== null && root._battery.isLaptopBattery
    readonly property bool batteryCharging: root.hasBattery && root._battery.state === UPowerDeviceState.Charging
    readonly property int  batteryPercent: root._battery ? Math.round(root._battery.percentage * 100) : 0
    // "3 h 05" / "42 min" until empty (or full while charging); "" when unknown.
    readonly property string batteryEta: {
        if (!root.hasBattery) return ""
        var s = root.batteryCharging ? root._battery.timeToFull : root._battery.timeToEmpty
        if (!(s > 60)) return ""
        var h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60)
        if (m === 60) { h++; m = 0 }
        return h > 0 ? h + " h " + (m < 10 ? "0" : "") + m : m + " min"
    }

    // ── Formatting ───────────────────────────────────────────────
    // 4:05 or 1:02:03. Countdowns round up, elapsed times round down.
    function clock(ms, roundDown) {
        var t = Math.max(0, roundDown ? Math.floor(ms / 1000) : Math.ceil(ms / 1000))
        var h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), s = t % 60
        var ss = (s < 10 ? "0" : "") + s
        if (h > 0) return h + ":" + (m < 10 ? "0" : "") + m + ":" + ss
        return m + ":" + ss
    }

    // Temperature in the locale's unit (°F in the US), e.g. "41°".
    readonly property bool fahrenheit: Qt.locale().measurementSystem === Locale.ImperialUSSystem
    function temp(celsius) {
        return Math.round(root.fahrenheit ? celsius * 9 / 5 + 32 : celsius) + "°"
    }

    // ── Alerts (short, then gone) ────────────────────────────────
    property var _urgent: []
    readonly property var topUrgent: root._urgent.length > 0 ? root._urgent[root._urgent.length - 1] : null

    function _pushUrgent(kind, title, subtitle, icon, ttlMs) {
        var now = Date.now()
        var entry = { id: kind + "_" + now, kind: kind, title: title || "", subtitle: subtitle || "",
                      icon: icon || "", expiresAt: now + (ttlMs || 4000) }
        var list = root._urgent.filter(function(e) { return e.kind !== kind })
        list.push(entry)
        root._urgent = list
    }

    function dismissUrgent() {
        if (root._urgent.length > 0) root._urgent = root._urgent.slice(0, root._urgent.length - 1)
    }

    function notifyIncoming(appName, summary, appIcon) {
        if (!ShellConfig.options.topbar.notchNotifications) return
        root._pushUrgent("notification", appName || I18n.tr("Notification"), summary, appIcon, 4500)
    }

    // An alert under the pointer stays; it gets a short grace period once the pointer leaves.
    function _pruneUrgent() {
        if (root.hoverPeek || root._urgent.length === 0) return
        var now = Date.now()
        var kept = root._urgent.filter(function(e) { return e.expiresAt > now })
        if (kept.length !== root._urgent.length) root._urgent = kept
    }

    onHoverPeekChanged: {
        if (root.hoverPeek || root._urgent.length === 0) return
        var until = Date.now() + 1500
        root._urgent = root._urgent.map(function(e) {
            return e.expiresAt < until ? Object.assign({}, e, { expiresAt: until }) : e
        })
    }

    Timer { interval: 400; running: root._urgent.length > 0; repeat: true; onTriggered: root._pruneUrgent() }

    readonly property bool alarmFiring: AlarmState.firingAlarmId !== ""
    readonly property bool timerFiring: TimerState.firing

    // Bluetooth: alert when a device connects, with its battery when known.
    property var _btKnownConnected: ({})
    property bool _btPrimed: false

    function _checkBluetoothTransitions() {
        var devices = BluetoothState.devices
        var now = {}
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i]
            if (d.connected) now[d.address || d.name] = d
        }
        if (root._btPrimed && root._armed) {
            for (var key in now) {
                if (root._btKnownConnected[key]) continue
                var dev = now[key]
                var pct = BluetoothState.batteryPercent(dev)
                root._pushUrgent("bluetooth", dev.name || "Bluetooth",
                                 I18n.tr("Connecté") + (pct >= 0 ? " · " + pct + "%" : ""),
                                 BluetoothState.deviceIcon(dev), 3500)
            }
        }
        var seen = {}
        for (var k in now) seen[k] = true
        root._btKnownConnected = seen
        root._btPrimed = true
    }

    Timer { interval: 1500; running: !GameMode.enabled; repeat: true; triggeredOnStart: true; onTriggered: root._checkBluetoothTransitions() }

    // Focus (do not disturb), set by NotifService: a short alert when it changes.
    property bool focusActive: false
    onFocusActiveChanged: {
        if (!root._armed) return
        root._pushUrgent("focus", I18n.tr("Focus"), root.focusActive ? I18n.tr("Activé") : I18n.tr("Désactivé"), "", 2200)
    }

    // Pomodoro: when a phase ends, offer to start the next one.
    Connections {
        target: PomodoroState
        // Checked a moment later: reset() changes the phase before it zeroes
        // the session count, and a reset is not worth an alert.
        function onPhaseChanged() { Qt.callLater(root._phaseAlert) }
    }

    function _phaseAlert() {
        if (!root._armed || root.expanded) return
        if (PomodoroState.phase === "work" && PomodoroState.cyclesCompleted === 0) return
        var brk = PomodoroState.phase !== "work"
        root._pushUrgent("pomodoro-phase",
                         brk ? I18n.tr("C'est l'heure de la pause") : I18n.tr("On s'y remet"),
                         brk ? I18n.tr("Session %1 sur %2 terminée")
                                   .replace("%1", ((PomodoroState.cyclesCompleted - 1) % PomodoroState.cyclesBeforeLongBreak) + 1)
                                   .replace("%2", PomodoroState.cyclesBeforeLongBreak)
                             : I18n.tr("Pause terminée"),
                         "", 12000)
    }

    // Jobs: one that needs an answer, or that ended without saying so itself.
    Connections {
        target: JobsState
        function onNeedsUser(job) {
            root._pushUrgent("job-wait", JobsState.title(job), JobsState.detail(job), JobsState.icon(job), 12000)
        }
        function onEnded(job) {
            if (job.quiet || job.ended - job.started < 10) return
            root._pushUrgent(job.state === "done" ? "job-done" : "job-failed", JobsState.title(job), JobsState.detail(job),
                             job.state === "done" ? "notch/check.svg" : "notch/alert-triangle.svg", 6000)
        }
    }

    // The other computer saved something this one doesn't have yet.
    Connections {
        target: SyncState
        function onNewChanges(count) {
            if (root.expanded) return
            root._pushUrgent("sync", I18n.tr("Dotfiles : %1 à récupérer").replace("%1", count),
                             I18n.tr("Récupère-les avant de continuer"), "notch/download-cloud.svg", 8000)
        }
    }

    // ── Live activities (shown in the idle notch) ────────────────
    readonly property bool timerActive: TimerState.running || (TimerState.totalMs > 0 && !TimerState.firing && TimerState.remainingAtPauseMs > 0)
    readonly property real pomodoroPhaseMs: PomodoroState.phase === "work" ? PomodoroState.workMinutes * 60000
                                          : PomodoroState.phase === "longBreak" ? PomodoroState.longBreakMinutes * 60000
                                          : PomodoroState.breakMinutes * 60000
    readonly property bool pomodoroActive: PomodoroState.running
                                           || (PomodoroState.remainingAtPauseMs > 0 && PomodoroState.remainingAtPauseMs < root.pomodoroPhaseMs - 1000)
    readonly property bool stopwatchActive: StopwatchState.running || StopwatchState.accumulatedMs > 0
    readonly property bool captureActive: MediaCaptureState.cameraActive || MediaCaptureState.micActive

    // Paused music stays in the notch for a while, so pausing it from the
    // island doesn't make the controls vanish under the pointer.
    property bool _mediaLinger: false
    Timer {
        id: _lingerTimer
        interval: 45000
        onTriggered: {
            if (root.hoverPeek || root.expanded) restart()
            else root._mediaLinger = false
        }
    }
    Connections {
        target: MprisState
        function onIsPlayingChanged() {
            if (MprisState.isPlaying) { _lingerTimer.stop(); root._mediaLinger = false }
            else { root._mediaLinger = true; _lingerTimer.restart() }
        }
    }
    readonly property bool mediaActive: MprisState.hasPlayer && MprisState.trackTitle !== ""
                                        && (MprisState.isPlaying || root._mediaLinger)

    // Most time-critical first: a running countdown beats the music.
    readonly property var activities: {
        var a = []
        if (root.timerActive) a.push("timer")
        if (root.pomodoroActive) a.push("pomodoro")
        if (root.mediaActive) a.push("media")
        if (JobsState.running.length > 0) a.push("job")
        if (root.stopwatchActive) a.push("stopwatch")
        if (GameMode.enabled) a.push("gamemode")
        if (a.length === 0 && root.captureActive) a.push("capture")
        return a
    }

    readonly property string ambientKind: root.activities.length > 0 ? root.activities[0] : "none"
    readonly property string primaryKind: root.alarmFiring ? "alarm"
                                        : root.timerFiring ? "timer-done"
                                        : root.topUrgent ? root.topUrgent.kind
                                        : root.ambientKind
    readonly property bool hasUrgentActivity: root.alerting

    // ── Live lyrics (opt-in) ─────────────────────────────────────
    readonly property bool lyricsWanted: ShellConfig.options.topbar.notchLyrics && root.mediaActive && MprisState.isPlaying
    property bool _lyricsWatching: false
    onLyricsWantedChanged: root._syncLyricsWatch()
    function _syncLyricsWatch() {
        if (root.lyricsWanted === root._lyricsWatching) return
        root._lyricsWatching = root.lyricsWanted
        LyricsState.watch(root.lyricsWanted)
        MprisState.watchPosition(root.lyricsWanted)
    }
    Component.onCompleted: root._syncLyricsWatch()
    Component.onDestruction: {
        if (!root._lyricsWatching) return
        LyricsState.watch(false)
        MprisState.watchPosition(false)
    }

    readonly property bool lyricsReady: root.lyricsWanted && LyricsState.status === "ok" && LyricsState.synced
    readonly property string lyricLine: {
        if (!root.lyricsReady) return ""
        var i = LyricsState.indexAt(MprisState.position)
        var t = i >= 0 ? LyricsState.lines[i].text : ""
        return t !== "" ? t : "♪"
    }
}
