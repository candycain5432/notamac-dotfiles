import QtQuick
import QtQuick.Layouts

// "CPU  [=====-----]  28 %"
RowLayout {
    id: r
    property var st
    property string label: ""
    property real value: 0
    property string valueText: ""
    spacing: 10

    DashText {
        Layout.preferredWidth: 34
        st: r.st
        text: r.label
        color: r.st.ink3
        font.pixelSize: 11
    }
    DashBar {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        st: r.st
        value: r.value
    }
    DashText {
        Layout.preferredWidth: 74
        horizontalAlignment: Text.AlignRight
        st: r.st
        text: r.valueText
        color: r.st.ink2
        font.pixelSize: 11
    }
}
