import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Next events from a Google Calendar iCal link (tools/dashboard-agenda.py).
ColumnLayout {
    id: a
    property var st
    property var config: ({})
    spacing: 8

    property var events: []
    property string status: "loading"
    property string message: ""

    function refresh() { if (!proc.running) proc.running = true }
    onConfigChanged: refresh()

    Process {
        id: proc
        command: ["python3", "-I", Quickshell.shellDir + "/tools/dashboard-agenda.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                var o = null
                try { o = JSON.parse(text) } catch (e) {}
                if (!o) {
                    a.status = "error"
                    a.message = "The calendar script failed"
                    return
                }
                a.status = o.status
                a.message = o.message || ""
                a.events = o.status === "ok" ? o.events : []
            }
        }
    }

    Timer {
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: a.refresh()
    }

    DashHeader {
        Layout.fillWidth: true
        st: a.st
        title: "Agenda"
    }

    Repeater {
        model: a.events
        delegate: RowLayout {
            id: ev
            required property var modelData
            Layout.fillWidth: true
            spacing: 12
            DashText {
                Layout.preferredWidth: 52
                Layout.alignment: Qt.AlignTop
                st: a.st
                text: ev.modelData.time
                font.family: a.st.display
                font.pixelSize: 12
                font.weight: Font.Bold
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                DashText {
                    Layout.fillWidth: true
                    st: a.st
                    text: ev.modelData.title
                    font.pixelSize: 12
                }
                DashText {
                    Layout.fillWidth: true
                    st: a.st
                    text: ev.modelData.day
                    color: a.st.ink3
                    font.pixelSize: 10
                }
            }
        }
    }

    DashText {
        visible: a.status !== "ok" || a.events.length === 0
        Layout.fillWidth: true
        st: a.st
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        color: a.st.ink3
        font.pixelSize: 11
        text: a.status === "ok" ? "Nothing in the next 7 days"
            : a.status === "no-url" ? "Add your Google Calendar link in ~/.config/lickintosh/dashboard.json"
            : a.status === "missing-deps" ? "Needs python-icalendar and python-recurring-ical-events"
            : a.status === "loading" ? "Loading…"
            : a.message
    }
}
