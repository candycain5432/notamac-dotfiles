import QtQuick
import QtQuick.VectorImage
import QtQuick.Effects
import Quickshell

// A monochrome SVG icon in an exact colour: a plain fill cut out by the
// icon's shape (MultiEffect colorization shifts colours: orange came out
// yellow). `icon` is relative to assets/icons, or an absolute path.
Item {
    id: root

    property string icon: ""
    property color tint: "#FFFFFF"
    property real size: 16

    implicitWidth: root.size
    implicitHeight: root.size

    VectorImage {
        id: shapeSrc
        anchors.fill: parent
        visible: false
        source: root.icon === "" ? ""
              : root.icon.startsWith("/") ? "file://" + root.icon
              : Qt.resolvedUrl(Quickshell.shellDir + "/assets/icons/" + root.icon)
        preferredRendererType: VectorImage.CurveRenderer
        layer.enabled: true
        layer.smooth: true
    }

    Rectangle {
        id: fillSrc
        anchors.fill: parent
        visible: false
        color: root.tint
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: parent
        visible: root.icon !== ""
        source: fillSrc
        maskEnabled: true
        maskSource: shapeSrc
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
