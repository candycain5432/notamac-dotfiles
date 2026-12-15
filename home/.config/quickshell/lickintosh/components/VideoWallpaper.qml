import QtQuick
import QtMultimedia
import qs.components.glass

Item {
    id: root

    property string source: ""
    property bool paused: false

    readonly property bool run: !root.paused
    readonly property bool ready: output.visible && player.position > 0

    // A frame of the current source has reached the output. Until one has, pausing would leave
    // the output empty, and the desktop black: the still image is not drawn under a video.
    property bool hasFrame: false

    onRunChanged: {
        if (root.run) player.play()
        else if (root.hasFrame) player.pause()
        // else it pauses itself on its first frame, below.
    }

    MediaPlayer {
        id: player
        source: root.source !== "" ? "file://" + root.source : ""
        loops: MediaPlayer.Infinite
        videoOutput: output
        audioOutput: null
        // Even when it starts paused (on battery, Game Mode, locked), it plays to its first frame.
        onSourceChanged: {
            root.hasFrame = false
            if (source != "") player.play()
        }
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.LoadedMedia) player.play()
        onErrorOccurred: function(error, errorString) { console.warn("[wallpaper video] " + errorString) }
    }

    // Holds the first frame when paused. Disabled once a frame is shown, so playback runs no JS per frame.
    Connections {
        target: output.videoSink
        enabled: !root.hasFrame
        function onVideoFrameChanged() {
            root.hasFrame = true
            if (!root.run) player.pause()
        }
    }

    function grabFrame() {
        if (!output.visible || output.width <= 0) return
        output.grabToImage(function(result) {
            GlassWallpaper.videoGrab = result
            GlassWallpaper.videoUrl = result.url.toString()
        }, Qt.size(Math.min(1920, output.width), Math.min(1080, output.height)))
    }

    onSourceChanged: {
        GlassWallpaper.videoUrl = ""
        grabTimer.restart()
    }

    Timer {
        id: grabTimer
        interval: 900
        repeat: false
        onTriggered: root.grabFrame()
    }

    Connections {
        target: player
        function onPlaybackStateChanged() { if (player.playbackState === MediaPlayer.PlayingState) grabTimer.restart() }
    }

    Component.onDestruction: GlassWallpaper.videoUrl = ""

    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        visible: player.playbackState !== MediaPlayer.StoppedState && player.hasVideo
    }
}
