pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services

// Dropdown for the top bar's memory indicator (local patch).
Item {
    id: root
    signal closeRequested()
    property bool needsKeyboard: false

    implicitHeight: content.implicitHeight + 24

    readonly property int level: MemoryPressure.level
    readonly property color amber: Theme.isLight ? "#c25e00" : "#ff9f0a"
    readonly property color levelColor: level === 2 ? Theme.danger : level === 1 ? amber : Theme.success
    readonly property string home: Quickshell.env("HOME")

    // The process list is only polled while this panel is open.
    property bool _watching: false
    function _syncWatch() {
        if (visible === _watching) return
        _watching = visible
        MemoryPressure.procWatchers += visible ? 1 : -1
        if (visible) MemoryPressure.refreshNow()
    }
    onVisibleChanged: _syncWatch()
    Component.onCompleted: _syncWatch()
    Component.onDestruction: if (_watching) MemoryPressure.procWatchers -= 1

    // Quit needs two clicks: the first arms the button ("Sure?") for 3 s.
    property int armedPid: -1
    Timer {
        id: _disarm
        interval: 3000
        onTriggered: root.armedPid = -1
    }

    function openTerminal(title, args) {
        Quickshell.execDetached(["kitty", "--title", title].concat(args))
        root.closeRequested()
    }

    function rescueText() {
        var r = MemoryPressure.lastRescue
        if (r) {
            var t = Qt.formatDateTime(r.time, new Date().toDateString() === r.time.toDateString() ? "HH:mm" : "ddd HH:mm")
            var what = MemoryPressure.isTab(r.name) ? "a Zen tab" : MemoryPressure.friendlyName(r.name)
            return "Last rescue " + t + ": earlyoom closed " + what + " (" + MemoryPressure.formatSize(r.kb) + ") to keep everything else running."
        }
        if (MemoryPressure.earlyoomState === "active")
            return "earlyoom is on guard: if memory runs out, it closes one app (a Zen tab first) instead of letting the desktop crash."
        return "earlyoom isn't running, so running out of memory can crash sound, the keyring and more. Run: sudo bash ~/sys-improve/install.sh"
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true

            CFText {
                text: "Memory"
                font.pixelSize: 15
                font.weight: Font.Bold
            }
            Item { Layout.fillWidth: true }
            CFText {
                text: Math.round(MemoryPressure.usedFraction * 100) + "%"
                font.pixelSize: 15
                font.weight: Font.Bold
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 8
                implicitHeight: 8
                radius: 4
                color: root.levelColor
            }
            CFText {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: root.level === 2 ? "Almost out of memory: an app may be closed soon"
                    : root.level === 1 ? "Memory is getting full"
                    : "Plenty of memory free"
                gray: true
                font.pixelSize: 12
                font.weight: Font.Bold
            }
        }

        // RAM
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                CFText { text: "In use"; font.pixelSize: 12 }
                Item { Layout.fillWidth: true }
                CFText {
                    text: MemoryPressure.formatSize(MemoryPressure.usedKb) + " of " + MemoryPressure.formatSize(MemoryPressure.totalKb)
                    gray: true
                    font.pixelSize: 12
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 6
                radius: 3
                color: Theme.controlTrack
                Rectangle {
                    width: parent.width * MemoryPressure.usedFraction
                    height: parent.height
                    radius: 3
                    color: root.levelColor
                    Behavior on width { NumberAnimation { duration: 300 } }
                }
            }
        }

        // Compressed swap (zram)
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: MemoryPressure.swapTotalKb > 0

            RowLayout {
                Layout.fillWidth: true
                CFText { text: "Compressed swap"; font.pixelSize: 12 }
                Item { Layout.fillWidth: true }
                CFText {
                    text: MemoryPressure.formatSize(MemoryPressure.swapUsedKb) + " of " + MemoryPressure.formatSize(MemoryPressure.swapTotalKb)
                    gray: true
                    font.pixelSize: 12
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 6
                radius: 3
                color: Theme.controlTrack
                Rectangle {
                    width: parent.width * MemoryPressure.swapFraction
                    height: parent.height
                    radius: 3
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: 300 } }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.separator
        }

        CFText {
            text: "Using the most memory"
            gray: true
            font.pixelSize: 11
            font.weight: Font.Bold
        }

        CFText {
            visible: MemoryPressure.topProcs.length === 0
            text: "Checking…"
            gray: true
            font.pixelSize: 12
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Repeater {
                model: MemoryPressure.topProcs.slice(0, 6)

                Rectangle {
                    id: procRow
                    required property var modelData
                    readonly property bool armed: root.armedPid === modelData.pid
                    readonly property bool showButton: modelData.action !== "" && (rowMouse.containsMouse || armed)

                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: 7
                    color: rowMouse.containsMouse ? Theme.fillHover : "transparent"

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 4
                        spacing: 8

                        CFText {
                            Layout.fillWidth: true
                            text: procRow.modelData.label
                            font.pixelSize: 13
                            elide: Text.ElideRight
                        }
                        // The size, swapped for the Quit / Close tab button on hover.
                        Item {
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 70
                            implicitHeight: 22

                            CFText {
                                anchors.right: parent.right
                                anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: MemoryPressure.formatSize(procRow.modelData.kb)
                                gray: true
                                font.pixelSize: 12
                                opacity: procRow.showButton ? 0 : 1
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                            }

                            Rectangle {
                                id: btn
                                anchors.fill: parent
                                radius: 6
                                opacity: procRow.showButton ? 1 : 0
                                enabled: procRow.showButton
                                color: procRow.armed ? Theme.danger : (btnMouse.containsMouse ? Theme.fillControlHover : Theme.fillControl)
                                Behavior on opacity { NumberAnimation { duration: 120 } }

                                CFText {
                                    id: btnText
                                    anchors.centerIn: parent
                                    text: procRow.armed ? "Sure?" : procRow.modelData.action
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: procRow.armed ? "#ffffff" : Theme.ink(btnText, false)
                                }
                                MouseArea {
                                    id: btnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (procRow.armed) {
                                            MemoryPressure.quit(procRow.modelData.pid)
                                            root.armedPid = -1
                                        } else {
                                            root.armedPid = procRow.modelData.pid
                                            _disarm.restart()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.separator
        }

        CFText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: root.rescueText()
            gray: true
            font.pixelSize: 12
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.separator
        }

        Repeater {
            model: [
                { label: "What happened?", title: "What happened", args: ["--hold", root.home + "/.local/bin/whathappened", "1h"] },
                { label: "Mac Health…", title: "Mac Health", args: [root.home + "/.local/bin/mac-health"] }
            ]

            MouseArea {
                id: linkRow
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 24
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openTerminal(modelData.title, modelData.args)

                CFText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: linkRow.modelData.label
                    font.pixelSize: 13
                    color: linkRow.containsMouse ? Theme.accent : Theme.ink(this, false)
                }
            }
        }
    }
}
