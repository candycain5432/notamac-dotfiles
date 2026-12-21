import QtQuick
import QtQuick.Shapes

// Circular progress, starting at 12 o'clock. value: 0..1
Item {
    id: root

    property real value: 0
    property color color: "#FF9F0A"
    property color trackColor: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.24)
    property real thickness: 3

    readonly property real _r: Math.max(0, Math.min(root.width, root.height) / 2 - root.thickness / 2)
    readonly property real _v: Math.max(0, Math.min(1, root.value))

    implicitWidth: 20
    implicitHeight: 20

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.trackColor
            strokeWidth: root.thickness
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root._r; radiusY: root._r
                startAngle: 0; sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root._v > 0.001 ? root.color : "transparent"
            strokeWidth: root.thickness
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: root._r; radiusY: root._r
                startAngle: -90; sweepAngle: 360 * root._v
            }
        }
    }
}
