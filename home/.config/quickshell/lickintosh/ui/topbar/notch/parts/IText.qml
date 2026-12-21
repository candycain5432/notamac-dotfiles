import QtQuick

// Text in the island's type style.
Text {
    property bool rounded: false
    property bool display: false

    color: "#FFFFFF"
    font.family: rounded ? "SF Pro Rounded" : display ? "SF Pro Display" : "SF Pro Text"
    font.pixelSize: 13
    font.features: { "tnum": 1 }
    elide: Text.ElideRight
    maximumLineCount: 1
}
