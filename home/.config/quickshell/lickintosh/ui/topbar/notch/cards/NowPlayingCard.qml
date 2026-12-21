import QtQuick
import Quickshell
import qs.services
import qs.components
import qs.ui.topbar.notch.parts

// Now Playing: art, title, a seek bar, transport controls and the live
// lyrics switch. With no player, a button opens the music app.
Card {
    id: root

    required property Item island

    readonly property bool has: MprisState.hasPlayer && MprisState.trackTitle !== ""
    readonly property color tint: root.island.tint
    readonly property color gray: "#A1A1A6"

    // First music app found, for the "Open" button when nothing plays.
    readonly property var musicApp: {
        var ids = ["spotify", "com.spotify.Client", "spotify-launcher", "freetube"]
        for (var i = 0; i < ids.length; i++) {
            var e = DesktopEntries.byId(ids[i])
            if (e) return e
        }
        return null
    }

    function fmt(sec) {
        var s = Math.max(0, Math.floor(sec)), h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60)
        var ss = ("0" + (s % 60)).slice(-2)
        return h > 0 ? h + ":" + ("0" + m).slice(-2) + ":" + ss : m + ":" + ss
    }

    clip: true

    Component.onCompleted: MprisState.watchPosition(true)
    Component.onDestruction: MprisState.watchPosition(false)

    // Glow from the album colour
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: root.has
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.22) }
            GradientStop { position: 1.0; color: Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.03) }
        }
    }

    // ── Playing ──────────────────────────────────────────────────
    Item {
        anchors.fill: parent
        visible: root.has

        PlayerArt {
            id: art
            x: 14
            y: 14
            width: 78
            height: 78
            r: 14
            source: root.island.artSource
        }

        Column {
            x: art.x + art.width + 14
            y: art.y + 4
            width: parent.width - x - 14 - lyricsBtn.width
            spacing: 3

            MarqueeText {
                width: parent.width
                text: MprisState.trackTitle
                color: "#FFFFFF"
                pixelSize: 15
                weight: Font.DemiBold
                fade: 14
            }
            IText {
                width: parent.width
                text: MprisState.trackArtist
                visible: text !== ""
                color: "#D1D1D6"
                font.pixelSize: 13
            }
            IText {
                width: parent.width
                text: NotchState.lyricsReady ? NotchState.lyricLine : MprisState.trackAlbum
                visible: text !== ""
                color: NotchState.lyricsReady ? root.tint : "#8E8E93"
                font.pixelSize: 12
                font.weight: NotchState.lyricsReady ? Font.Medium : Font.Normal
            }
            IText {
                width: parent.width
                text: MprisState.identity
                visible: text !== ""
                color: "#6C6C70"
                font.pixelSize: 11
            }
        }

        // Live lyrics in the notch
        PlayerBtn {
            id: lyricsBtn
            anchors.right: parent.right
            anchors.rightMargin: 8
            y: 10
            width: 30
            height: 30
            gw: 16
            gh: 16
            kind: "lyrics"
            on: ShellConfig.options.topbar.notchLyrics
            onClicked: ShellConfig.options.topbar.notchLyrics = !ShellConfig.options.topbar.notchLyrics
        }

        // Seek bar
        Item {
            id: seek
            x: 16
            y: art.y + art.height + 12
            width: parent.width - 32
            height: 12

            readonly property real len: MprisState.length
            readonly property real frac: len > 0 ? Math.max(0, Math.min(1, MprisState.position / len)) : 0
            property bool dragging: false
            property bool hold: false
            property real dragFrac: 0
            readonly property real shown: (dragging || hold) ? dragFrac : frac

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: seekMa.containsMouse || seek.dragging ? 6 : 4
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.18)
                Behavior on height { NumberAnimation { duration: 120 } }

                Rectangle {
                    width: parent.width * seek.shown
                    height: parent.height
                    radius: parent.radius
                    color: "#FFFFFF"
                }
            }

            MouseArea {
                id: seekMa
                anchors.fill: parent
                anchors.topMargin: -6
                anchors.bottomMargin: -6
                hoverEnabled: true
                enabled: MprisState.canSeek && seek.len > 0
                cursorShape: Qt.PointingHandCursor
                function fracAt(x) { return Math.max(0, Math.min(1, x / seek.width)) }
                onPressed: (m) => { seek.dragging = true; seek.dragFrac = fracAt(m.x) }
                onPositionChanged: (m) => { if (pressed) seek.dragFrac = fracAt(m.x) }
                onReleased: {
                    MprisState.seek(seek.dragFrac * seek.len)
                    seek.dragging = false
                    seek.hold = true
                    holdTimer.restart()
                }
            }

            Timer { id: holdTimer; interval: 900; onTriggered: seek.hold = false }
        }

        IText {
            anchors.left: seek.left
            y: seek.y + seek.height + 2
            visible: seek.len > 0
            rounded: true
            text: root.fmt(seek.shown * seek.len)
            color: "#8E8E93"
            font.pixelSize: 11
        }
        IText {
            anchors.right: seek.right
            y: seek.y + seek.height + 2
            visible: seek.len > 0
            rounded: true
            text: "-" + root.fmt(seek.len - seek.shown * seek.len)
            color: "#8E8E93"
            font.pixelSize: 11
        }

        // Transport
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            spacing: 4

            PlayerBtn {
                width: 34; height: 32; gw: 17; gh: 15
                kind: "shuffle"
                on: MprisState.shuffle
                enabledBtn: MprisState.shuffleSupported
                onClicked: MprisState.toggleShuffle()
            }
            PlayerBtn {
                width: 40; height: 32; gw: 22; gh: 19
                kind: "prev"
                enabledBtn: MprisState.canGoPrevious
                onClicked: MprisState.previous()
            }
            PlayerBtn {
                width: 44; height: 32; gw: 22; gh: 22
                kind: MprisState.isPlaying ? "pause" : "play"
                enabledBtn: MprisState.canTogglePlaying
                onClicked: MprisState.togglePlaying()
            }
            PlayerBtn {
                width: 40; height: 32; gw: 22; gh: 19
                kind: "next"
                enabledBtn: MprisState.canGoNext
                onClicked: MprisState.next()
            }
            PlayerBtn {
                width: 34; height: 32; gw: 17; gh: 15
                kind: "repeat"
                on: MprisState.loopActive
                badge: MprisState.loopTrack ? "1" : ""
                enabledBtn: MprisState.loopSupported
                onClicked: MprisState.cycleLoop()
            }
        }
    }

    // ── Nothing playing ──────────────────────────────────────────
    Column {
        anchors.centerIn: parent
        visible: !root.has
        spacing: 10

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 52
            height: 52
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.08)
            Glyph { anchors.centerIn: parent; icon: "notch/music.svg"; tint: "#8E8E93"; size: 24 }
        }

        IText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr("Rien en lecture")
            color: "#D1D1D6"
            font.pixelSize: 14
            font.weight: Font.Medium
        }

        PillButton {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.musicApp !== null
            text: root.musicApp ? I18n.tr("Ouvrir %1").replace("%1", root.musicApp.name) : ""
            icon: "notch/play.svg"
            onClicked: {
                root.musicApp.execute()
                NotchState.close()
            }
        }
    }
}
