import QtQuick
import QtQuick.Layouts

// Small-caps section title with an optional right-hand note and a hairline under it.
ColumnLayout {
    id: h
    property var st
    property string title: ""
    property string trailing: ""
    spacing: 5

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        DashText {
            st: h.st
            text: h.title.toUpperCase()
            font.pixelSize: 10
            font.weight: Font.Bold
            font.letterSpacing: 1.6
        }
        Item { Layout.fillWidth: true }
        DashText {
            st: h.st
            visible: h.trailing !== ""
            Layout.maximumWidth: 160
            text: h.trailing
            color: h.st.ink3
            font.pixelSize: 10
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: h.st.rule
    }
}
