import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.components
import qs.ui.topbar.notch.parts

// What the island shows under the pointer, or by itself for an alert:
// the running activity with its controls, an alert, or (with nothing going
// on) a glance at the weather, the to-do list and the battery.
FadeLayer {
    id: root

    required property Item island

    readonly property string kind: NotchState.primaryKind
    readonly property real wantedHeight: root.heightFor(root.kind)

    readonly property color orange: "#FF9F0A"
    readonly property color green: "#32D74B"
    readonly property color red: "#FF6961"
    readonly property color purple: "#BF8AFF"
    readonly property color gray: "#9A9AA0"

    function heightFor(k) {
        switch (k) {
        case "media":
        case "job":            return 86
        case "alarm":
        case "timer-done":
        case "pomodoro-phase": return 100
        case "notification":   return 76
        case "bluetooth":
        case "job-wait":
        case "job-done":
        case "job-failed":
        case "sync":
        case "focus":          return 62
        default:               return 66
        }
    }

    function colorFor(k) {
        switch (k) {
        case "timer":
        case "stopwatch": return root.orange
        case "pomodoro":  return PomodoroState.phase === "work" ? root.red : root.green
        default:          return "#FFFFFF"
        }
    }

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    function phaseLabel() {
        if (PomodoroState.phase === "work") {
            var n = PomodoroState.cyclesBeforeLongBreak
            return I18n.tr("Focus") + " · " + ((PomodoroState.cyclesCompleted % n) + 1) + "/" + n
        }
        return PomodoroState.phase === "longBreak" ? I18n.tr("Grande pause") : I18n.tr("Petite pause")
    }

    Loader {
        x: 16
        y: 12
        width: root.width - 32
        height: root.wantedHeight - 24
        sourceComponent: {
            switch (root.kind) {
            case "media":          return mediaC
            case "timer":
            case "pomodoro":
            case "stopwatch":      return countC
            case "job":            return jobC
            case "gamemode":       return gameC
            case "capture":        return captureC
            case "alarm":          return alarmC
            case "timer-done":     return timerDoneC
            case "pomodoro-phase": return phaseC
            case "notification":   return notifC
            case "bluetooth":
            case "job-wait":
            case "job-done":
            case "job-failed":
            case "sync":
            case "focus":          return deviceC
            default:               return glanceC
            }
        }
    }

    // ── Music ────────────────────────────────────────────────────
    Component {
        id: mediaC

        Item {
            Component.onCompleted: MprisState.watchPosition(true)
            Component.onDestruction: MprisState.watchPosition(false)

            PlayerArt {
                id: art
                width: 48
                height: 48
                r: 11
                source: root.island.artSource
            }

            Column {
                x: art.width + 12
                width: parent.width - x - controls.width - 6
                anchors.verticalCenter: art.verticalCenter
                spacing: 2

                MarqueeText {
                    width: parent.width
                    text: MprisState.trackTitle
                    color: "#FFFFFF"
                    pixelSize: 13.5
                    weight: Font.DemiBold
                    fade: 12
                }

                IText {
                    width: parent.width
                    text: NotchState.lyricsReady ? NotchState.lyricLine : MprisState.trackArtist
                    color: NotchState.lyricsReady ? root.island.tint : root.gray
                    font.pixelSize: 12
                }
            }

            Row {
                id: controls
                anchors.right: parent.right
                anchors.verticalCenter: art.verticalCenter

                PlayerBtn {
                    width: 30; height: 30; gw: 17; gh: 15
                    kind: "prev"
                    enabledBtn: MprisState.canGoPrevious
                    onClicked: MprisState.previous()
                }
                PlayerBtn {
                    width: 32; height: 30; gw: 18; gh: 18
                    kind: MprisState.isPlaying ? "pause" : "play"
                    enabledBtn: MprisState.canTogglePlaying
                    onClicked: MprisState.togglePlaying()
                }
                PlayerBtn {
                    width: 30; height: 30; gw: 17; gh: 15
                    kind: "next"
                    enabledBtn: MprisState.canGoNext
                    onClicked: MprisState.next()
                }
            }

            Rectangle {
                y: art.height + 10
                width: parent.width
                height: 3
                radius: 1.5
                color: Qt.rgba(1, 1, 1, 0.16)
                visible: MprisState.length > 0

                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, MprisState.position / Math.max(1, MprisState.length)))
                    height: parent.height
                    radius: parent.radius
                    color: root.island.tint
                    Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
                }
            }
        }
    }

    // ── Long-running job ─────────────────────────────────────────
    Component {
        id: jobC

        Item {
            id: jb
            readonly property var j: JobsState.lead
            readonly property bool known: jb.j !== null && typeof jb.j.progress === "number"
            readonly property bool waits: jb.j !== null && jb.j.state === "waiting"
            readonly property color c: jb.waits ? root.orange : "#409CFF"

            Rectangle {
                id: jbg
                width: 38; height: 38; radius: 11
                color: root.alpha(jb.c, 0.2)
                Glyph { anchors.centerIn: parent; icon: jb.j ? JobsState.icon(jb.j) : ""; tint: jb.c; size: 18 }
            }
            Column {
                x: jbg.width + 12
                width: parent.width - x - pct.width - 10
                anchors.verticalCenter: jbg.verticalCenter
                IText { width: parent.width; text: jb.j ? JobsState.title(jb.j) : ""; elide: Text.ElideMiddle; font.pixelSize: 14; font.weight: Font.DemiBold }
                IText { width: parent.width; text: jb.j ? JobsState.detail(jb.j) : ""; color: jb.waits ? root.orange : root.gray; font.pixelSize: 12 }
            }
            IText {
                id: pct
                anchors.right: parent.right
                anchors.verticalCenter: jbg.verticalCenter
                rounded: true
                text: jb.known && !jb.waits ? Math.round(jb.j.progress * 100) + "%"
                    : JobsState.running.length > 1 ? "+" + (JobsState.running.length - 1) : ""
                color: jb.known ? "#FFFFFF" : root.gray
                font.pixelSize: jb.known ? 18 : 13
                font.weight: Font.DemiBold
            }
            Meter {
                y: 52
                width: parent.width
                height: 5
                visible: jb.known
                value: jb.known ? jb.j.progress : 0
                color: jb.c
            }
        }
    }

    // ── Timer, focus session, stopwatch ──────────────────────────
    Component {
        id: countC

        Item {
            id: cnt
            readonly property string k: root.kind
            readonly property color c: root.colorFor(k)
            readonly property bool running: k === "timer" ? TimerState.running
                                          : k === "pomodoro" ? PomodoroState.running
                                          : StopwatchState.running

            ActivityIcon {
                id: icon
                anchors.verticalCenter: parent.verticalCenter
                kind: cnt.k
                size: 34
                accent: cnt.c
                value: cnt.k === "timer" ? (TimerState.totalMs > 0 ? TimerState.remainingMs / TimerState.totalMs : 0)
                     : cnt.k === "pomodoro" ? (NotchState.pomodoroPhaseMs > 0 ? PomodoroState.remainingMs / NotchState.pomodoroPhaseMs : 0)
                     : 0
            }

            Column {
                x: icon.width + 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                IText {
                    text: cnt.k === "timer" ? I18n.tr("Minuteur")
                        : cnt.k === "pomodoro" ? root.phaseLabel()
                        : I18n.tr("Chronomètre")
                    color: root.gray
                    font.pixelSize: 12
                }
                IText {
                    rounded: true
                    text: cnt.k === "timer" ? NotchState.clock(TimerState.remainingMs)
                        : cnt.k === "pomodoro" ? NotchState.clock(PomodoroState.remainingMs)
                        : NotchState.clock(StopwatchState.elapsedMs, true)
                    color: cnt.c
                    opacity: cnt.running ? 1 : 0.6
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                IconButton {
                    glyph: cnt.running ? "pause" : "play"
                    tint: cnt.c
                    fill: root.alpha(cnt.c, 0.22)
                    size: 34
                    onClicked: {
                        var k = cnt.k
                        if (k === "timer") TimerState.running ? TimerState.pause() : TimerState.resume()
                        else if (k === "pomodoro") PomodoroState.running ? PomodoroState.pause() : PomodoroState.start()
                        else StopwatchState.toggle()
                    }
                }
                IconButton {
                    icon: cnt.k === "pomodoro" ? "notch/skip-forward.svg"
                        : cnt.k === "timer" ? "notch/x.svg" : "notch/rotate-ccw.svg"
                    tint: "#E5E5EA"
                    size: 34
                    onClicked: {
                        var k = cnt.k
                        if (k === "timer") TimerState.cancel()
                        else if (k === "pomodoro") PomodoroState.skip()
                        else StopwatchState.reset()
                    }
                }
            }
        }
    }

    // ── Nothing going on: a glance ───────────────────────────────
    Component {
        id: glanceC

        Item {
            id: gl
            readonly property int todo: TasksState.pending.length

            WeatherIconGlyph {
                id: wicon
                visible: WeatherState.available
                anchors.verticalCenter: parent.verticalCenter
                kind: WeatherState.kind
                size: 34
            }

            Column {
                x: wicon.visible ? wicon.width + 10 : 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - side.width - 8
                spacing: 0

                IText {
                    width: parent.width
                    display: true
                    text: WeatherState.available ? NotchState.temp(WeatherState.tempC)
                                                 : Qt.locale(I18n.lang).toString(new Date(), "dddd d MMMM")
                    font.pixelSize: WeatherState.available ? 21 : 15
                    font.weight: Font.DemiBold
                }
                IText {
                    width: parent.width
                    visible: text !== ""
                    text: WeatherState.available
                          ? I18n.tr(WeatherState.description) + (WeatherState.city ? " · " + WeatherState.city : "")
                          : ""
                    color: root.gray
                    font.pixelSize: 12
                }
            }

            Column {
                id: side
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Row {
                    anchors.right: parent.right
                    spacing: 5
                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "notch/check-circle.svg"
                        tint: gl.todo > 0 ? "#FFFFFF" : root.green
                        size: 12
                    }
                    IText {
                        text: gl.todo > 0
                              ? I18n.tr("%1 à faire").replace("%1", gl.todo)
                              : I18n.tr("Rien à faire")
                        color: "#E5E5EA"
                        font.pixelSize: 12
                    }
                }

                Row {
                    anchors.right: parent.right
                    spacing: 5
                    visible: NotchState.hasBattery
                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: NotchState.batteryCharging ? "notch/battery-charging.svg" : "notch/battery.svg"
                        tint: NotchState.batteryCharging ? root.green : NotchState.batteryPercent <= 20 ? root.red : root.gray
                        size: 13
                    }
                    IText {
                        text: NotchState.batteryEta === "" ? NotchState.batteryPercent + "%"
                              : (NotchState.batteryCharging ? I18n.tr("Pleine dans %1") : I18n.tr("Encore %1"))
                                    .replace("%1", NotchState.batteryEta)
                        color: root.gray
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    // ── Game Mode ────────────────────────────────────────────────
    Component {
        id: gameC

        Item {
            Rectangle {
                id: gbg
                width: 36; height: 36; radius: 18
                anchors.verticalCenter: parent.verticalCenter
                color: root.alpha(root.red, 0.2)
                Glyph {
                    anchors.centerIn: parent
                    icon: Quickshell.env("HOME") + "/.icons/MacTahoe/actions/symbolic/gamepad-symbolic.svg"
                    tint: root.red
                    size: 18
                }
            }
            Column {
                x: gbg.width + 12
                width: parent.width - x - off.width - 8
                anchors.verticalCenter: parent.verticalCenter
                IText { width: parent.width; text: I18n.tr("Mode Jeu"); font.pixelSize: 14; font.weight: Font.DemiBold }
                IText { width: parent.width; text: I18n.tr("Animations, flou et ombres désactivés"); color: root.gray; font.pixelSize: 12 }
            }
            PillButton {
                id: off
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Désactiver")
                textColor: root.red
                fill: root.alpha(root.red, 0.18)
                onClicked: GameMode.disable()
            }
        }
    }

    // ── Camera or microphone in use ──────────────────────────────
    Component {
        id: captureC

        Item {
            id: cap
            readonly property bool cam: MediaCaptureState.cameraActive
            readonly property color c: cam ? root.green : root.orange

            Rectangle {
                id: cbg
                width: 36; height: 36; radius: 18
                anchors.verticalCenter: parent.verticalCenter
                color: root.alpha(cap.c, 0.2)
                Glyph { anchors.centerIn: parent; icon: cap.cam ? "notch/camera.svg" : "notch/mic.svg"; tint: cap.c; size: 17 }
            }
            Column {
                x: cbg.width + 12
                width: parent.width - x
                anchors.verticalCenter: parent.verticalCenter
                IText {
                    width: parent.width
                    text: cap.cam ? I18n.tr("Caméra utilisée") : I18n.tr("Micro utilisé")
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                IText {
                    width: parent.width
                    text: (cap.cam ? MediaCaptureState.cameraApps : MediaCaptureState.micApps).join(", ")
                    color: root.gray
                    font.pixelSize: 12
                }
            }
        }
    }

    // ── Alerts ───────────────────────────────────────────────────
    // Icon in a tinted circle, a title and a subtitle, buttons underneath.
    component AlertHead: Item {
        id: head
        property string icon: ""
        property color tint: "#FFFFFF"
        property string title: ""
        property string subtitle: ""
        property color subtitleColor: "#9A9AA0"
        property bool pulse: false

        height: 38

        Rectangle {
            id: hbg
            width: 38; height: 38; radius: 19
            color: Qt.rgba(head.tint.r, head.tint.g, head.tint.b, 0.2)

            SequentialAnimation on scale {
                running: head.pulse
                loops: Animation.Infinite
                NumberAnimation { to: 1.12; duration: 520; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 520; easing.type: Easing.InOutSine }
            }

            Glyph { anchors.centerIn: parent; icon: head.icon; tint: head.tint; size: 18 }
        }

        Column {
            x: hbg.width + 12
            width: head.width - x
            anchors.verticalCenter: hbg.verticalCenter
            IText { width: parent.width; text: head.title; font.pixelSize: 14; font.weight: Font.DemiBold }
            IText { width: parent.width; visible: text !== ""; text: head.subtitle; color: head.subtitleColor; font.pixelSize: 12 }
        }
    }

    Component {
        id: alarmC

        Item {
            id: al
            readonly property var alarm: {
                for (var i = 0; i < AlarmState.alarms.length; i++)
                    if (AlarmState.alarms[i].id === AlarmState.firingAlarmId) return AlarmState.alarms[i]
                return null
            }

            AlertHead {
                width: parent.width
                icon: "notch/bell.svg"
                tint: root.orange
                pulse: true
                title: al.alarm && al.alarm.label ? al.alarm.label : I18n.tr("Alarme")
                subtitle: al.alarm ? String(al.alarm.hour).padStart(2, "0") + ":" + String(al.alarm.minute).padStart(2, "0") : ""
            }

            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 8
                PillButton { text: I18n.tr("Répéter (9 min)"); onClicked: AlarmState.snoozeFiringAlarm(9) }
                PillButton { text: I18n.tr("Arrêter"); bold: true; textColor: "#000000"; fill: root.orange; onClicked: AlarmState.dismissFiringAlarm() }
            }
        }
    }

    Component {
        id: timerDoneC

        Item {
            AlertHead {
                width: parent.width
                icon: "notch/clock.svg"
                tint: root.orange
                pulse: true
                title: I18n.tr("Minuteur terminé")
                subtitle: TimerState.totalMs > 0 ? NotchState.clock(TimerState.totalMs) : ""
            }

            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 8
                PillButton { text: "+1 min"; onClicked: TimerState.start(60000) }
                PillButton { text: I18n.tr("Arrêter"); bold: true; textColor: "#000000"; fill: root.orange; onClicked: TimerState.dismissFiring() }
            }
        }
    }

    Component {
        id: phaseC

        Item {
            id: ph
            readonly property bool brk: PomodoroState.phase !== "work"
            readonly property color c: brk ? root.green : root.red

            AlertHead {
                width: parent.width
                icon: ph.brk ? "notch/coffee.svg" : "notch/target.svg"
                tint: ph.c
                title: NotchState.topUrgent ? NotchState.topUrgent.title : ""
                subtitle: NotchState.topUrgent ? NotchState.topUrgent.subtitle : ""
            }

            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 8
                PillButton { text: I18n.tr("Plus tard"); onClicked: NotchState.dismissUrgent() }
                PillButton {
                    text: ph.brk ? I18n.tr("Lancer la pause") : I18n.tr("Lancer le focus")
                    bold: true
                    textColor: "#000000"
                    fill: ph.c
                    onClicked: { PomodoroState.start(); NotchState.dismissUrgent() }
                }
            }
        }
    }

    Component {
        id: notifC

        Item {
            Rectangle {
                id: nbg
                width: 40; height: 40; radius: 11
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(1, 1, 1, 0.1)

                AppImage {
                    id: nicon
                    anchors.centerIn: parent
                    width: 28; height: 28
                    iconRef: NotchState.topUrgent ? NotchState.topUrgent.icon : ""
                }
                Glyph {
                    anchors.centerIn: parent
                    visible: nicon.status !== Image.Ready
                    icon: "notch/bell.svg"
                    size: 17
                }
            }

            Column {
                x: nbg.width + 12
                width: parent.width - x
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                IText { width: parent.width; text: NotchState.topUrgent ? NotchState.topUrgent.title : ""; color: root.gray; font.pixelSize: 12 }
                IText {
                    width: parent.width
                    text: NotchState.topUrgent ? NotchState.topUrgent.subtitle : ""
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                }
            }
        }
    }

    Component {
        id: deviceC

        Item {
            id: dv
            readonly property bool isFocus: root.kind === "focus"
            readonly property color other: root.kind === "job-done" ? root.green : root.kind === "job-failed" ? root.red
                                         : root.kind === "job-wait" ? root.orange : "#64D2FF"

            AlertHead {
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                icon: dv.isFocus ? "notch/moon.svg" : (NotchState.topUrgent && NotchState.topUrgent.icon ? NotchState.topUrgent.icon : "notch/bluetooth.svg")
                tint: dv.isFocus ? (NotchState.focusActive ? root.purple : root.gray) : dv.other
                title: NotchState.topUrgent ? NotchState.topUrgent.title : ""
                subtitle: NotchState.topUrgent ? NotchState.topUrgent.subtitle : ""
                subtitleColor: dv.isFocus ? (NotchState.focusActive ? root.purple : root.gray)
                             : root.kind === "bluetooth" ? root.green : root.kind === "job-wait" ? root.orange : root.gray
            }
        }
    }
}
