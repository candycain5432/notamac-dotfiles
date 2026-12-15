import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Workspace strip under the clock: one numbered pill per workspace. The one this
// screen is showing is mint and wider, ones with windows are solid, empty ones are
// outlined. Click a pill to switch to it. Workspaces 1-5 are always shown; higher
// ones appear while they are in use.
//
// The state comes from hyprctl, refreshed on Hyprland's events (no polling):
// Quickshell's own workspace list reports every workspace as id -1 under
// Hyprland's Lua config.
Item {
    id: w
    property var st

    readonly property int always: 5
    readonly property int maximum: 10
    property int activeId: 0
    property var occupied: []

    readonly property string screenName: QsWindow.window && QsWindow.window.screen
        ? QsWindow.window.screen.name : ""

    readonly property var shownIds: {
        var ids = []
        for (var i = 1; i <= w.always; i++) ids.push(i)
        var extra = w.occupied.concat([w.activeId])
        for (var j = 0; j < extra.length; j++) {
            var id = extra[j]
            if (id > w.always && id <= w.maximum && ids.indexOf(id) < 0) ids.push(id)
        }
        return ids.sort(function(a, b) { return a - b })
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    function apply(text) {
        var d
        try { d = JSON.parse(text) } catch (e) { return }
        var occ = []
        for (var i = 0; i < (d.ws || []).length; i++) {
            if (d.ws[i].id > 0 && d.ws[i].windows > 0) occ.push(d.ws[i].id)
        }
        w.occupied = occ
        var mine = null, focused = null
        for (var k = 0; k < (d.mon || []).length; k++) {
            var m = d.mon[k]
            if (m.name === w.screenName) mine = m
            if (m.focused) focused = m
        }
        var mon = mine || focused || (d.mon && d.mon[0])
        if (mon && mon.activeWorkspace && mon.activeWorkspace.id > 0) w.activeId = mon.activeWorkspace.id
    }

    property bool _again: false
    function refresh() {
        if (query.running) { w._again = true; return }
        query.running = true
    }

    Process {
        id: query
        command: ["sh", "-c", "printf '{\"ws\":%s,\"mon\":%s}' \"$(hyprctl -j workspaces)\" \"$(hyprctl -j monitors)\""]
        stdout: StdioCollector { onStreamFinished: w.apply(text) }
        onExited: if (w._again) { w._again = false; w.refresh() }
    }

    Timer { id: soon; interval: 40; onTriggered: w.refresh() }

    readonly property var events: [
        "workspace", "workspacev2", "createworkspace", "createworkspacev2",
        "destroyworkspace", "destroyworkspacev2", "moveworkspace", "moveworkspacev2",
        "focusedmon", "focusedmonv2", "openwindow", "closewindow", "movewindow",
        "movewindowv2", "monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2"
    ]

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (w.events.indexOf(event.name) < 0) return
            // With one screen the switch can be shown straight away; the refresh
            // below confirms it (and fills in which workspaces have windows).
            if (event.name === "workspacev2" && Quickshell.screens.length === 1) {
                var id = parseInt(event.data)
                if (id > 0) w.activeId = id
            }
            soon.restart()
        }
    }

    Component.onCompleted: refresh()

    Row {
        id: row
        spacing: 8
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.35
            shadowBlur: 0.6
            shadowVerticalOffset: 2
            shadowHorizontalOffset: 0
        }

        Repeater {
            model: w.maximum

            Item {
                id: slot
                required property int index
                readonly property int wsId: slot.index + 1
                readonly property bool focused: w.activeId === slot.wsId
                readonly property bool occupied: w.occupied.indexOf(slot.wsId) >= 0

                visible: w.shownIds.indexOf(slot.wsId) >= 0
                width: slot.focused ? 48 : 28
                height: 28
                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: slot.focused ? w.st.mint
                         : slot.occupied ? Qt.rgba(1, 1, 1, mouse.containsMouse ? 0.34 : 0.22)
                         : Qt.rgba(1, 1, 1, mouse.containsMouse ? 0.14 : 0)
                    border.width: slot.focused || slot.occupied ? 0 : 1.5
                    border.color: Qt.rgba(1, 1, 1, 0.34)
                    Behavior on color { ColorAnimation { duration: 150 } }
                }

                Text {
                    anchors.centerIn: parent
                    text: slot.wsId
                    color: slot.focused ? "#10241a" : slot.occupied ? w.st.ink : w.st.ink3
                    font.family: w.st.display
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    font.features: { "tnum": 1 }
                    renderType: Text.NativeRendering
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (slot.focused) return
                        Hyprland.dispatch("hl.dsp.focus({ workspace = " + slot.wsId + ", on_current_monitor = true })")
                    }
                }
            }
        }
    }
}
