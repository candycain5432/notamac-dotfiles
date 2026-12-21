import QtQuick
import qs.services

// A layer of island content: fades in once the shape has mostly grown,
// and out quickly before it shrinks.
Item {
    id: layer

    property bool shown: false
    property int delayIn: ShellMotion.spatial(0.26)

    opacity: 0
    visible: opacity > 0.001
    scale: 0.96 + 0.04 * opacity

    states: State {
        name: "on"
        when: layer.shown
        PropertyChanges { layer.opacity: 1 }
    }

    transitions: [
        Transition {
            to: "on"
            SequentialAnimation {
                PauseAnimation { duration: layer.delayIn }
                NumberAnimation { property: "opacity"; duration: ShellMotion.effects(1.3); easing.type: Easing.OutCubic }
            }
        },
        Transition {
            from: "on"
            NumberAnimation { property: "opacity"; duration: ShellMotion.effects(0.55); easing.type: Easing.OutCubic }
        }
    ]
}
