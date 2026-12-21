import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Io

// Frameless desktop dashboard drawn straight on the wallpaper:
//   left: weather, to-do, lyrics + now playing   centre: date + clock, workspaces
//   right: updates (repo + AUR), system, GitHub   (the agenda widget is not placed)
// Settings: ~/.config/lickintosh/dashboard.json ("enabled", "widgets", "icalUrl"),
// changed from Settings -> Desktop & Dock (tools/dashboard-config.py).
Item {
    id: dash

    property var config: ({})
    readonly property bool on: dash.config.enabled !== false
    visible: dash.on

    // A widget that is off is not loaded at all, so its timers and fetches stop too.
    function show(id) {
        var w = dash.config.widgets
        return dash.on && !(w && w[id] === false)
    }

    QtObject {
        id: style
        readonly property color ink: "#f4f7f5"
        readonly property color ink2: Qt.rgba(0.96, 0.97, 0.96, 0.84)
        readonly property color ink3: Qt.rgba(0.96, 0.97, 0.96, 0.66)
        readonly property color mint: "#a7dcc4"
        readonly property color rule: Qt.rgba(1, 1, 1, 0.24)
        readonly property color track: Qt.rgba(1, 1, 1, 0.16)
        readonly property color shadow: Qt.rgba(0, 0, 0, 0.45)
        readonly property string font: "Inter"
        readonly property string display: "Inter Display"
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/lickintosh/dashboard.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { dash.config = JSON.parse(text()) } catch (e) {}
        }
    }

    // To-do rows before the list scrolls: 6 on screens up to 800 px tall (the
    // MacBook: 2560x1600 at 2x), one more for every 27 px (one row) beyond that,
    // so a 1080 px screen shows 16.
    readonly property int taskRows: 6 + Math.floor(Math.max(0, Screen.height - 800) / 27)

    // 32 px menu bar at the top; the dock sits in the bottom middle.
    readonly property int topY: 32 + 20
    readonly property int side: 30
    readonly property int bottomGap: 22

    Loader {
        id: clockLoader
        active: dash.show("clock")
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: dash.topY - 8
        sourceComponent: DashClock { st: style }
    }

    // Under the clock, or in its place when the clock is off.
    Loader {
        active: dash.show("workspaces")
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: clockLoader.active ? clockLoader.bottom : parent.top
        anchors.topMargin: clockLoader.active ? 2 : dash.topY
        sourceComponent: DashWorkspaces { st: style }
    }

    ColumnLayout {
        x: dash.side
        y: dash.topY
        width: 290
        height: dash.height - dash.topY - dash.bottomGap
        spacing: 26
        layer.enabled: true
        layer.effect: DashHalo {}

        Loader { Layout.fillWidth: true; active: dash.show("weather"); visible: active; sourceComponent: DashWeather { st: style } }
        Loader { Layout.fillWidth: true; active: dash.show("tasks"); visible: active; sourceComponent: DashTasks { st: style; maxRows: dash.taskRows } }
        Item { Layout.fillHeight: true }
        Loader { Layout.fillWidth: true; active: dash.show("media"); visible: active; sourceComponent: DashMedia { st: style } }
    }

    ColumnLayout {
        x: dash.width - dash.side - width
        y: dash.topY
        width: 320
        height: dash.height - dash.topY - dash.bottomGap
        spacing: 26
        layer.enabled: true
        layer.effect: DashHalo {}

        Loader { Layout.fillWidth: true; active: dash.show("updates"); visible: active; sourceComponent: DashUpdates { st: style } }
        Loader { Layout.fillWidth: true; active: dash.show("system"); visible: active; sourceComponent: DashSystem { st: style } }
        Item { Layout.fillHeight: true }
        Loader { Layout.fillWidth: true; active: dash.show("github"); visible: active; sourceComponent: DashGithub { st: style } }
    }
}
