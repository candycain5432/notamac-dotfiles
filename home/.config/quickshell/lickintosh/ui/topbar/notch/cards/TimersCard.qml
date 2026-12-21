import QtQuick
import qs.services
import qs.ui.topbar.notch.parts

// Timer (quick presets), focus sessions (pomodoro) and a stopwatch, one tab each.
Card {
    id: root

    readonly property color orange: "#FF9F0A"
    readonly property color red: "#FF6961"
    readonly property color green: "#32D74B"
    readonly property color focusColor: PomodoroState.phase === "work" ? root.red : root.green

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    // ── Tabs ─────────────────────────────────────────────────────
    Rectangle {
        id: tabBar
        x: 10
        y: 10
        width: parent.width - 20
        height: 28
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.07)

        readonly property real tabW: (width - 4) / 3

        Rectangle {
            x: 2 + NotchState.timerTab * tabBar.tabW
            y: 2
            width: tabBar.tabW
            height: 24
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.16)
            Behavior on x { NumberAnimation { duration: ShellMotion.spatial(0.5); easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.spatialCurve } }
        }

        Row {
            x: 2
            y: 2

            Repeater {
                model: [
                    { icon: "notch/clock.svg",  live: NotchState.timerActive,     color: root.orange },
                    { icon: "notch/target.svg", live: NotchState.pomodoroActive,  color: root.focusColor },
                    { icon: "notch/watch.svg",  live: NotchState.stopwatchActive, color: root.orange }
                ]

                delegate: Item {
                    id: tab
                    required property var modelData
                    required property int index

                    width: tabBar.tabW
                    height: 24

                    Glyph {
                        anchors.centerIn: parent
                        icon: tab.modelData.icon
                        size: 14
                        tint: tab.modelData.live ? tab.modelData.color
                            : NotchState.timerTab === tab.index ? "#FFFFFF" : "#8E8E93"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotchState.timerTab = tab.index
                    }
                }
            }
        }
    }

    Item {
        id: pane
        x: 12
        y: tabBar.y + tabBar.height + 8
        width: parent.width - 24
        height: parent.height - y - 10

        // ── Timer ────────────────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: NotchState.timerTab === 0

            // Presets when no timer is set
            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -4
                visible: !NotchState.timerActive && !TimerState.firing
                spacing: 8

                IText {
                    text: I18n.tr("Minuteur")
                    color: "#8E8E93"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }

                Grid {
                    columns: 3
                    rowSpacing: 6
                    columnSpacing: 6

                    Repeater {
                        model: [1, 3, 5, 10, 15, 30]

                        delegate: PillButton {
                            required property int modelData
                            width: (pane.width - 12) / 3
                            h: 30
                            padX: 0
                            text: modelData + " min"
                            fontSize: 12
                            fill: Qt.rgba(1, 1, 1, 0.08)
                            onClicked: TimerState.start(modelData * 60000)
                        }
                    }
                }
            }

            // Running or paused timer
            Item {
                anchors.fill: parent
                visible: NotchState.timerActive || TimerState.firing

                ProgressRing {
                    id: tring
                    width: 92
                    height: 92
                    anchors.verticalCenter: parent.verticalCenter
                    thickness: 5
                    color: root.orange
                    value: TimerState.totalMs > 0 ? TimerState.remainingMs / TimerState.totalMs : 0

                    IText {
                        anchors.centerIn: parent
                        rounded: true
                        text: NotchState.clock(TimerState.remainingMs)
                        color: TimerState.running ? "#FFFFFF" : "#A1A1A6"
                        font.pixelSize: TimerState.remainingMs >= 3600000 ? 15 : 19
                        font.weight: Font.DemiBold
                    }
                }

                Column {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    IconButton {
                        glyph: TimerState.running ? "pause" : "play"
                        tint: root.orange
                        fill: root.alpha(root.orange, 0.22)
                        size: 34
                        onClicked: TimerState.running ? TimerState.pause() : TimerState.resume()
                    }
                    IconButton {
                        icon: "notch/x.svg"
                        tint: "#E5E5EA"
                        size: 34
                        onClicked: TimerState.cancel()
                    }
                }
            }
        }

        // ── Focus (pomodoro) ─────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: NotchState.timerTab === 1

            ProgressRing {
                id: fring
                width: 92
                height: 92
                anchors.verticalCenter: parent.verticalCenter
                thickness: 5
                color: root.focusColor
                value: NotchState.pomodoroPhaseMs > 0 ? PomodoroState.remainingMs / NotchState.pomodoroPhaseMs : 0

                Column {
                    anchors.centerIn: parent
                    spacing: 0

                    IText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        rounded: true
                        text: NotchState.clock(PomodoroState.remainingMs)
                        color: PomodoroState.running ? "#FFFFFF" : "#A1A1A6"
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                    }
                    IText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: PomodoroState.phase === "work" ? I18n.tr("Focus")
                            : PomodoroState.phase === "longBreak" ? I18n.tr("Grande pause") : I18n.tr("Petite pause")
                        color: root.focusColor
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                }
            }

            // Sessions done in this round
            Row {
                anchors.horizontalCenter: fring.horizontalCenter
                anchors.top: fring.bottom
                anchors.topMargin: 6
                spacing: 4

                Repeater {
                    model: PomodoroState.cyclesBeforeLongBreak
                    delegate: Rectangle {
                        required property int index
                        width: 5
                        height: 5
                        radius: 2.5
                        color: index < PomodoroState.cyclesCompleted % PomodoroState.cyclesBeforeLongBreak
                               ? root.red : Qt.rgba(1, 1, 1, 0.18)
                    }
                }
            }

            Column {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                IconButton {
                    glyph: PomodoroState.running ? "pause" : "play"
                    tint: root.focusColor
                    fill: root.alpha(root.focusColor, 0.22)
                    size: 32
                    onClicked: PomodoroState.running ? PomodoroState.pause() : PomodoroState.start()
                }
                IconButton {
                    icon: "notch/skip-forward.svg"
                    tint: "#E5E5EA"
                    size: 32
                    onClicked: PomodoroState.skip()
                }
                IconButton {
                    icon: "notch/rotate-ccw.svg"
                    tint: "#E5E5EA"
                    size: 32
                    onClicked: PomodoroState.reset()
                }
            }
        }

        // ── Stopwatch ────────────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: NotchState.timerTab === 2

            Column {
                anchors.centerIn: parent
                spacing: 14

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter

                    IText {
                        anchors.baseline: tenths.baseline
                        rounded: true
                        text: NotchState.clock(StopwatchState.elapsedMs, true)
                        color: StopwatchState.running ? "#FFFFFF" : "#D1D1D6"
                        font.pixelSize: 30
                        font.weight: Font.DemiBold
                    }
                    IText {
                        id: tenths
                        rounded: true
                        text: "." + Math.floor((StopwatchState.elapsedMs % 1000) / 100)
                        color: "#8E8E93"
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10

                    IconButton {
                        icon: "notch/rotate-ccw.svg"
                        tint: "#E5E5EA"
                        size: 36
                        enabledBtn: StopwatchState.running || StopwatchState.accumulatedMs > 0
                        onClicked: StopwatchState.reset()
                    }
                    IconButton {
                        glyph: StopwatchState.running ? "pause" : "play"
                        tint: StopwatchState.running ? root.orange : root.green
                        fill: root.alpha(StopwatchState.running ? root.orange : root.green, 0.22)
                        size: 36
                        onClicked: StopwatchState.toggle()
                    }
                }
            }
        }
    }
}
