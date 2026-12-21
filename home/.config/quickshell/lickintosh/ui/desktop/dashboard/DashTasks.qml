import QtQuick
import QtQuick.Layouts
import qs.services

// To-do list shared with Spotlight ("todo <text>" adds one). Click to tick off:
// ticked tasks move down to a "Done" section, and unticking one puts it back
// where it was (both lists keep the saved order of TasksState.tasks).
ColumnLayout {
    id: t
    property var st
    // Rows shown before the list scrolls; Dashboard.qml raises it on tall screens.
    property int maxRows: 6
    spacing: 8

    DashHeader {
        Layout.fillWidth: true
        st: t.st
        title: "To do"
        trailing: TasksState.pending.length > 0 ? TasksState.pending.length + " left" : ""
    }

    // Scrolls with wheel/trackpad past maxRows rows (19 px + 8 px gap each), no scrollbar.
    Flickable {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, t.maxRows * 19 + (t.maxRows - 1) * 8)
        contentWidth: width
        contentHeight: rows.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ColumnLayout {
            id: rows
            width: list.width
            spacing: 8

            Repeater {
                model: TasksState.pending
                delegate: taskRow
            }
            DashText {
                visible: TasksState.done.length > 0
                Layout.topMargin: TasksState.pending.length > 0 ? 4 : 0
                st: t.st
                text: "Done · " + TasksState.done.length
                color: t.st.ink3
                font.pixelSize: 10
            }
            Repeater {
                model: TasksState.done
                delegate: taskRow
            }
        }
    }

    DashText {
        visible: TasksState.tasks.length === 0
        Layout.fillWidth: true
        st: t.st
        text: "Nothing to do. Add one in Spotlight: todo …"
        color: t.st.ink3
        font.pixelSize: 11
    }

    // One task row; used by both the open and the Done section.
    Component {
        id: taskRow
        Item {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 19

            Rectangle {
                id: box
                anchors.verticalCenter: parent.verticalCenter
                width: 13
                height: 13
                radius: 6.5
                color: row.modelData.done ? t.st.mint : (ma.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : "transparent")
                border.width: 1.5
                border.color: row.modelData.done ? t.st.mint : t.st.ink2
            }
            DashText {
                anchors.left: box.right
                anchors.leftMargin: 9
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                st: t.st
                text: row.modelData.text
                color: row.modelData.done ? t.st.ink3 : t.st.ink
                font.pixelSize: 12
                font.strikeout: row.modelData.done
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: TasksState.toggleTask(row.modelData.id)
            }
        }
    }
}
