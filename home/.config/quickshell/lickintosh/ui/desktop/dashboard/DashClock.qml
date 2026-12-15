import QtQuick
import QtQuick.Effects

// Big centred 24-hour clock with the date above it.
Item {
    id: c
    property var st
    property date now: new Date()

    implicitWidth: col.implicitWidth
    implicitHeight: col.implicitHeight

    // Ticks every second but the text only changes once a minute, so the
    // shadow layer below is only re-rendered then.
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: c.now = new Date()
    }

    Column {
        id: col
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: -18

        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.35
            shadowBlur: 0.8
            shadowVerticalOffset: 2
            shadowHorizontalOffset: 0
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: c.now.toLocaleDateString(Qt.locale("en_US"), "dddd, MMMM d")
            color: c.st.ink2
            font.family: c.st.display
            font.pixelSize: 21
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(c.now, "HH:mm")
            color: c.st.mint
            font.family: c.st.display
            font.pixelSize: 140
            font.weight: Font.Black
            font.letterSpacing: -3
        }
    }
}
