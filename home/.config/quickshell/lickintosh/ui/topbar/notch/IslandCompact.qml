import QtQuick
import Quickshell
import qs.services
import qs.ui.topbar.notch.parts

// The idle notch with a live activity in its "ears": what is running on the
// left, its time or an equalizer on the right. A second activity shows as a
// small icon, and a dot tells the camera or microphone is in use.
FadeLayer {
    id: root

    required property Item island

    readonly property string primary: NotchState.activities.length > 0 ? NotchState.activities[0] : ""
    readonly property string secondary: NotchState.activities.length > 1 ? NotchState.activities[1] : ""
    readonly property bool privacy: NotchState.captureActive && root.primary !== "capture"
    readonly property bool lyrics: root.primary === "media" && NotchState.lyricsReady

    readonly property real iconSize: root.island.notchStyle ? 18 : 15
    readonly property real pad: root.island.notchStyle ? 11 : 6
    readonly property real gap: 6

    readonly property string trailingText: root.textFor(root.primary)
    readonly property real trailingW: root.primary === "media" ? equalizer.implicitWidth
                                    : root.trailingText !== "" ? measure.implicitWidth
                                    : 0
    readonly property real rightW: root.trailingW
                                   + (root.secondary !== "" ? root.gap + root.iconSize * 0.8 : 0)
                                   + (root.privacy ? root.gap + 6 : 0)
    readonly property real ear: root.pad + Math.max(root.iconSize, root.rightW) + 8
    readonly property real bodyW: root.lyrics ? 250 : root.island.idleW
    readonly property real wantedWidth: Math.round(root.bodyW + 2 * root.ear)

    function colorFor(kind) {
        switch (kind) {
        case "timer":
        case "stopwatch": return "#FF9F0A"
        case "pomodoro":  return PomodoroState.phase === "work" ? "#FF6961" : "#32D74B"
        case "media":     return root.island.tint
        case "gamemode":  return "#FF6B6B"
        case "capture":   return MediaCaptureState.cameraActive ? "#32D74B" : "#FF9F0A"
        case "job":       return JobsState.lead && JobsState.lead.state === "waiting" ? "#FF9F0A" : "#409CFF"
        default:          return "#FFFFFF"
        }
    }

    function textFor(kind) {
        switch (kind) {
        case "timer":     return NotchState.clock(TimerState.remainingMs)
        case "pomodoro":  return NotchState.clock(PomodoroState.remainingMs)
        case "stopwatch": return NotchState.clock(StopwatchState.elapsedMs, true)
        case "job":       return JobsState.lead ? JobsState.short(JobsState.lead) : ""
        default:          return ""
        }
    }

    function ringFor(kind) {
        if (kind === "job") return JobsState.lead && typeof JobsState.lead.progress === "number" ? JobsState.lead.progress : -1
        if (kind === "timer") return TimerState.totalMs > 0 ? TimerState.remainingMs / TimerState.totalMs : 0
        if (kind === "pomodoro") return NotchState.pomodoroPhaseMs > 0 ? PomodoroState.remainingMs / NotchState.pomodoroPhaseMs : 0
        return 0
    }

    function isRunning(kind) {
        switch (kind) {
        case "timer":     return TimerState.running
        case "pomodoro":  return PomodoroState.running
        case "stopwatch": return StopwatchState.running
        case "media":     return MprisState.isPlaying
        default:          return true
        }
    }

    IText {
        id: measure
        visible: false
        rounded: true
        text: root.trailingText
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }

    // Left ear
    ActivityIcon {
        x: root.pad
        anchors.verticalCenter: parent.verticalCenter
        kind: root.primary
        size: root.iconSize
        accent: root.colorFor(root.primary)
        art: root.island.artSource
        icon: JobsState.lead ? JobsState.icon(JobsState.lead) : ""
        value: root.ringFor(root.primary)
    }

    // Lyrics line in the middle
    IText {
        id: lyricText
        property string line: NotchState.lyricLine
        property string shownLine: line

        x: root.ear
        width: root.width - 2 * root.ear
        anchors.verticalCenter: parent.verticalCenter
        visible: root.lyrics
        horizontalAlignment: Text.AlignHCenter
        text: shownLine
        color: "#F2F2F7"
        font.pixelSize: 13
        font.weight: Font.Medium

        onLineChanged: lyricSwap.restart()

        SequentialAnimation {
            id: lyricSwap
            NumberAnimation { target: lyricText; property: "opacity"; to: 0; duration: 110; easing.type: Easing.InCubic }
            ScriptAction { script: lyricText.shownLine = lyricText.line }
            NumberAnimation { target: lyricText; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
        }
    }

    // Right ear: time or equalizer, then a second activity, then the privacy dot.
    Row {
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.gap

        Equalizer {
            id: equalizer
            visible: root.primary === "media"
            anchors.verticalCenter: parent.verticalCenter
            height: root.iconSize - 2
            playing: MprisState.isPlaying
            color: root.island.tint
            opacity: MprisState.isPlaying ? 1 : 0.5
        }

        IText {
            visible: root.trailingText !== ""
            anchors.verticalCenter: parent.verticalCenter
            rounded: true
            text: root.trailingText
            color: root.colorFor(root.primary)
            opacity: root.isRunning(root.primary) ? 1 : 0.55
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }

        ActivityIcon {
            visible: root.secondary !== ""
            anchors.verticalCenter: parent.verticalCenter
            kind: root.secondary
            size: root.iconSize * 0.8
            accent: root.colorFor(root.secondary)
            art: root.island.artSource
            icon: JobsState.lead ? JobsState.icon(JobsState.lead) : ""
            value: root.ringFor(root.secondary)
        }

        Rectangle {
            visible: root.privacy
            anchors.verticalCenter: parent.verticalCenter
            width: 6
            height: 6
            radius: 3
            color: MediaCaptureState.cameraActive ? "#32D74B" : "#FF9F0A"
        }
    }
}
