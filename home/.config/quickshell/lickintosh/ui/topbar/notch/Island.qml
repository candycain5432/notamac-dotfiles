import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import qs.services
import qs.ui.topbar.notch.parts

// The Dynamic Island in the middle of the top bar.
//   idle      a small notch; running things (music, timers…) show in its "ears"
//   peek      pointer on it, or an alert: details and controls
//   expanded  clicked open: Now Playing, to-do, timers, system
// Style "notch" hangs from the top edge with curved shoulders like a MacBook
// notch; "island" is a floating pill.
Item {
    id: root

    property real barHeight: 32
    property real zoneLeft: 0
    property real zoneRight: 1280
    property real barWidth: 1280

    signal openNotifications()

    readonly property bool notchStyle: ShellConfig.options.topbar.notchStyle !== "island"
    readonly property bool hideIdle: ShellConfig.options.topbar.notchHideIdle

    readonly property bool expanded: NotchState.visualState === "expanded"
    readonly property bool peeking: NotchState.visualState === "peek"
    readonly property bool hasActivity: NotchState.activities.length > 0
    readonly property bool hidden: root.hideIdle && !root.expanded && !root.peeking && !root.hasActivity

    // Album art, and its colour for the equalizer, progress bars and glow.
    readonly property url artSource: {
        var p = MprisState.artUrl
        if (!p) return ""
        if (p.indexOf("/") === 0) return "file://" + encodeURI(p).replace(/#/g, "%23").replace(/\?/g, "%3F")
        return p
    }
    readonly property color tint: artTint.known ? artTint.tint : "#FFFFFF"

    ArtTint {
        id: artTint
        source: root.artSource
    }

    // ── Geometry ─────────────────────────────────────────────────
    readonly property real idleW: root.notchStyle ? 126 : 112
    readonly property real idleH: root.notchStyle ? root.barHeight : 24
    readonly property real topY: root.notchStyle ? 0 : Math.round((root.barHeight - root.idleH) / 2)
    readonly property real centerX: Math.max(root.zoneLeft + root.idleW / 2,
                                             Math.min(root.barWidth / 2, root.zoneRight - root.idleW / 2))
    readonly property real halfRoom: Math.max(0, Math.min(root.centerX - root.zoneLeft, root.zoneRight - root.centerX))

    readonly property real peekW: Math.round(Math.max(304, Math.min(372, 2 * root.halfRoom - 12)))
    readonly property real peekH: peekView.wantedHeight
    readonly property real compactW: compactView.wantedWidth
    readonly property real expW: Math.min(820, root.barWidth - 32)
    readonly property real expH: 246

    readonly property real targetW: root.expanded ? root.expW
                                  : root.peeking ? root.peekW
                                  : root.hasActivity ? root.compactW
                                  : root.idleW
    readonly property real targetH: root.expanded ? root.expH
                                  : root.peeking ? root.peekH
                                  : (root.hidden && root.notchStyle) ? 0
                                  : root.idleH
    readonly property real targetR: root.expanded ? (root.notchStyle ? 26 : 30)
                                  : root.peeking ? (root.notchStyle ? 22 : 24)
                                  : root.notchStyle ? 10 : root.idleH / 2
    readonly property real targetShoulder: root.expanded ? 14 : root.peeking ? 12 : 8

    readonly property int springMs: ShellMotion.spatial(0.9)

    // The item itself is the hit area (and the top bar's input mask): the
    // shape, but never smaller than the idle notch, so a hidden island can
    // still be hovered and clicked.
    x: root.centerX - root.width / 2
    y: 0
    width: Math.max(shape.width, root.idleW + 24)
    height: Math.max(shape.y + shape.height, root.barHeight)

    // ── Files dragged onto it go to the shelf ────────────────────
    DropArea {
        anchors.fill: parent
        onEntered: (drag) => {
            if (!drag.hasUrls) { drag.accepted = false; return }
            drag.accept(Qt.CopyAction)
            NotchState.dropEntered()
        }
        onExited: NotchState.dropLeft()
        onDropped: (drop) => {
            if (!drop.hasUrls) return
            drop.accept(Qt.CopyAction)
            NotchState.dropped(drop.urls)
        }
    }

    // ── Pointer ──────────────────────────────────────────────────
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: root.expanded ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: (mouse) => {
            if (root.expanded) return
            if (mouse.button === Qt.MiddleButton) {
                if (MprisState.hasPlayer) MprisState.togglePlaying()
                return
            }
            if (root.peeking && NotchState.primaryKind === "notification") {
                NotchState.dismissUrgent()
                root.openNotifications()
                return
            }
            hoverIn.stop()
            NotchState.open()
        }
    }

    HoverHandler {
        id: hover
        enabled: !root.expanded
        onHoveredChanged: {
            if (hovered) {
                hoverOut.stop()
                if (!NotchState.hoverPeek) hoverIn.restart()
            } else {
                hoverIn.stop()
                if (NotchState.hoverPeek) hoverOut.restart()
            }
        }
    }

    Timer { id: hoverIn;  interval: 140; onTriggered: NotchState.setHovered(true) }
    Timer { id: hoverOut; interval: 280; onTriggered: NotchState.setHovered(false) }

    // ── Shape ────────────────────────────────────────────────────
    Item {
        id: shape

        property real r: root.targetR
        property real s: root.targetShoulder

        x: (root.width - width) / 2
        y: root.topY
        width: root.targetW
        height: root.targetH
        opacity: root.hidden ? 0 : 1
        scale: (root.hidden && !root.notchStyle) ? 0.6 : 1

        Behavior on width   { NumberAnimation { duration: root.springMs; easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.spatialCurve } }
        Behavior on height  { NumberAnimation { duration: root.springMs; easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.spatialCurve } }
        Behavior on r       { NumberAnimation { duration: root.springMs; easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.spatialCurve } }
        Behavior on s       { NumberAnimation { duration: root.springMs; easing.type: Easing.OutCubic } }
        Behavior on scale   { NumberAnimation { duration: root.springMs; easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.spatialCurve } }
        Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(1.4); easing.type: Easing.OutCubic } }

        RectangularShadow {
            anchors.fill: body
            radius: body.bottomLeftRadius
            blur: 32
            spread: -4
            offset: Qt.vector2d(0, 12)
            color: Qt.rgba(0, 0, 0, 0.55)
            opacity: root.expanded ? 1 : root.peeking ? 0.7 : 0
            visible: opacity > 0.01

            Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(1.6) } }
        }

        // Concave shoulders that blend the notch into the top edge.
        Shape {
            id: leftShoulder
            readonly property real s: Math.max(0, Math.min(shape.s, body.height))
            visible: root.notchStyle && s > 0.5
            x: -s
            y: 0
            width: s
            height: s
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: "#000000"
                strokeColor: "transparent"
                strokeWidth: 0
                startX: 0; startY: 0
                PathLine { x: leftShoulder.s; y: 0 }
                PathLine { x: leftShoulder.s; y: leftShoulder.s }
                PathArc { x: 0; y: 0; radiusX: leftShoulder.s; radiusY: leftShoulder.s; direction: PathArc.Counterclockwise }
            }
        }

        Shape {
            id: rightShoulder
            readonly property real s: leftShoulder.s
            visible: leftShoulder.visible
            x: shape.width
            y: 0
            width: s
            height: s
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: "#000000"
                strokeColor: "transparent"
                strokeWidth: 0
                startX: 0; startY: 0
                PathLine { x: rightShoulder.s; y: 0 }
                PathArc { x: 0; y: rightShoulder.s; radiusX: rightShoulder.s; radiusY: rightShoulder.s; direction: PathArc.Counterclockwise }
                PathLine { x: 0; y: 0 }
            }
        }

        Rectangle {
            id: body
            readonly property real rr: Math.max(0, Math.min(shape.r, height / 2, width / 2))
            width: shape.width
            height: Math.max(0, shape.height)
            color: "#000000"
            antialiasing: true
            topLeftRadius: root.notchStyle ? 0 : rr
            topRightRadius: root.notchStyle ? 0 : rr
            bottomLeftRadius: rr
            bottomRightRadius: rr
        }

        Item {
            id: content
            anchors.fill: body
            clip: true

            IslandCompact {
                id: compactView
                island: root
                anchors.fill: parent
                shown: !root.expanded && !root.peeking && root.hasActivity
            }

            IslandPeek {
                id: peekView
                island: root
                width: root.peekW
                height: root.peekH
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                shown: root.peeking
            }

            FadeLayer {
                id: expandedLayer
                width: root.expW
                height: root.expH
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                shown: root.expanded
                delayIn: ShellMotion.spatial(0.32)

                Loader {
                    anchors.fill: parent
                    active: expandedLayer.shown || expandedLayer.visible
                    focus: true
                    sourceComponent: Component {
                        IslandExpanded { island: root }
                    }
                }
            }
        }
    }
}
