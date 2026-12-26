import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.services

// The small picture of a live activity: album art, a progress ring or an icon.
Item {
    id: root

    property string kind: ""
    property real size: 18
    property color accent: "#FFFFFF"
    property url art: ""
    property real value: 0      // ring progress, 0..1; a job that can't tell: -1
    property string icon: ""    // a job's own icon

    width: root.size
    height: root.size

    ClippingRectangle {
        anchors.fill: parent
        visible: root.kind === "media"
        radius: root.size * 0.28
        color: "#2C2C2E"

        Glyph {
            anchors.centerIn: parent
            size: root.size * 0.6
            icon: "notch/music.svg"
            tint: "#8E8E93"
            visible: artImg.status !== Image.Ready
        }

        Image {
            id: artImg
            anchors.fill: parent
            source: root.kind === "media" ? root.art : ""
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: MprisState.isPlaying ? 1 : 0.55
            Behavior on opacity { NumberAnimation { duration: 250 } }
        }
    }

    ProgressRing {
        anchors.fill: parent
        visible: root.kind === "timer" || root.kind === "pomodoro" || (root.kind === "job" && root.value >= 0)
        thickness: Math.max(2, root.size * 0.15)
        color: root.accent
        value: root.value
    }

    Glyph {
        anchors.centerIn: parent
        size: root.size * 0.95
        visible: root.kind === "stopwatch" || root.kind === "gamemode" || root.kind === "capture" || (root.kind === "job" && root.value < 0)
        tint: root.accent
        icon: root.kind === "job" ? root.icon
            : root.kind === "stopwatch" ? "notch/watch.svg"
            : root.kind === "gamemode" ? Quickshell.env("HOME") + "/.icons/MacTahoe/actions/symbolic/gamepad-symbolic.svg"
            : root.kind === "capture" ? (MediaCaptureState.cameraActive ? "notch/camera.svg" : "notch/mic.svg")
            : ""
    }
}
