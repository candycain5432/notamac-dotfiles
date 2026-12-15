import QtQuick
import qs.components

// Icon from lickintosh's assets/icons, turning mint on hover.
Item {
    id: b
    property var st
    property string icon: ""
    property int size: 14
    signal clicked

    implicitWidth: size + 8
    implicitHeight: size + 8
    opacity: enabled ? 1 : 0.35

    CFVI {
        anchors.centerIn: parent
        icon: b.icon
        size: b.size
        color: ma.containsMouse ? b.st.mint : b.st.ink
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
