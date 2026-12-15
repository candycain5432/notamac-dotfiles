import QtQuick
import QtQuick.Layouts
import qs.services
import qs.components

// Synced lyrics (lrclib, via LyricsState) above the now-playing card.
ColumnLayout {
    id: m
    property var st
    spacing: 9

    // Ask for lyrics and once-a-second position updates. LyricsState.watch()
    // would also switch position polling to 4x/second; skipped to save GPU,
    // so a new line can show up to a second late.
    Component.onCompleted: {
        LyricsState.watchers += 1
        MprisState.watchPosition(true)
    }
    Component.onDestruction: {
        LyricsState.watchers = Math.max(0, LyricsState.watchers - 1)
        MprisState.watchPosition(false)
    }

    readonly property int idx: LyricsState.synced ? LyricsState.indexAt(MprisState.position) : -1
    function line(i) {
        return i >= 0 && i < LyricsState.lines.length ? LyricsState.lines[i].text : ""
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 3
        visible: MprisState.hasPlayer && LyricsState.synced && LyricsState.lines.length > 0
        DashText {
            Layout.fillWidth: true
            st: m.st
            text: m.line(m.idx - 1)
            color: m.st.ink3
            font.pixelSize: 11
        }
        DashText {
            Layout.fillWidth: true
            st: m.st
            text: m.line(m.idx) || "♪"
            font.pixelSize: 15
            font.weight: Font.Bold
            wrapMode: Text.WordWrap
            maximumLineCount: 2
        }
        DashText {
            Layout.fillWidth: true
            st: m.st
            text: m.line(m.idx + 1)
            color: m.st.ink3
            font.pixelSize: 11
        }
    }

    DashHeader {
        Layout.fillWidth: true
        st: m.st
        title: "Now playing"
        trailing: MprisState.identity
    }

    RowLayout {
        visible: MprisState.hasPlayer
        Layout.fillWidth: true
        spacing: 12

        CFClippingRect {
            Layout.preferredWidth: 50
            Layout.preferredHeight: 50
            Layout.alignment: Qt.AlignTop
            radius: 10
            color: m.st.track

            Image {
                id: art
                anchors.fill: parent
                source: MprisState.artUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(100, 100)
                visible: status === Image.Ready
            }
            CFVI {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                icon: "notch/music.svg"
                size: 20
                color: m.st.ink2
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            DashText {
                Layout.fillWidth: true
                st: m.st
                text: MprisState.trackTitle || "Unknown track"
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            DashText {
                Layout.fillWidth: true
                st: m.st
                text: [MprisState.trackArtist, MprisState.trackAlbum].filter(function(s) { return s }).join(" · ")
                color: m.st.ink3
                font.pixelSize: 11
            }
            DashBar {
                Layout.fillWidth: true
                Layout.topMargin: 3
                implicitHeight: 3
                st: m.st
                value: MprisState.length > 0 ? MprisState.position / MprisState.length : 0
            }
            RowLayout {
                spacing: 14
                Layout.topMargin: 1
                DashIconButton {
                    st: m.st
                    icon: "notch/skip-back.svg"
                    enabled: MprisState.canGoPrevious
                    onClicked: MprisState.previous()
                }
                DashIconButton {
                    st: m.st
                    icon: MprisState.isPlaying ? "notch/pause.svg" : "notch/play.svg"
                    size: 16
                    enabled: MprisState.canTogglePlaying
                    onClicked: MprisState.togglePlaying()
                }
                DashIconButton {
                    st: m.st
                    icon: "notch/skip-forward.svg"
                    enabled: MprisState.canGoNext
                    onClicked: MprisState.next()
                }
            }
        }
    }

    DashText {
        visible: !MprisState.hasPlayer
        st: m.st
        text: "Nothing playing"
        color: m.st.ink3
        font.pixelSize: 11
    }
}
