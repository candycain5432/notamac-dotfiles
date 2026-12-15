import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// GitHub contribution grid (last 16 weeks), totals and latest commits.
// Data comes from tools/dashboard-github.py (gh CLI login), cached in
// ~/.cache/lickintosh/dashboard-github.json so it shows instantly at login.
ColumnLayout {
    id: g
    property var st
    spacing: 8

    property var d: ({})
    property real nowSec: Date.now() / 1000

    function agoSec(sec) {
        var s = Math.max(0, g.nowSec - sec)
        if (s < 3600) return Math.max(1, Math.round(s / 60)) + " min"
        if (s < 86400) return Math.round(s / 3600) + " h"
        return Math.round(s / 86400) + " d"
    }
    function ago(iso) {
        var t = Date.parse(iso)
        return isNaN(t) ? "" : g.agoSec(t / 1000)
    }
    function cell(level) {
        if (!level) return Qt.rgba(1, 1, 1, 0.10)
        return Qt.rgba(g.st.mint.r, g.st.mint.g, g.st.mint.b, [0, 0.35, 0.55, 0.78, 1][level])
    }

    FileView {
        path: Quickshell.env("HOME") + "/.cache/lickintosh/dashboard-github.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { g.d = JSON.parse(text()) } catch (e) {}
        }
    }
    Process {
        id: fetch
        command: ["python3", "-I", Quickshell.shellDir + "/tools/dashboard-github.py"]
    }
    Timer {
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!fetch.running) fetch.running = true
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: g.nowSec = Date.now() / 1000
    }

    DashHeader {
        Layout.fillWidth: true
        st: g.st
        title: "GitHub · @" + (g.d.login || "…")
        trailing: g.d.error ? "offline" : ""
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        Row {
            Layout.alignment: Qt.AlignTop
            spacing: 3
            Repeater {
                model: g.d.weeks || []
                delegate: Column {
                    id: wk
                    required property var modelData
                    spacing: 3
                    Repeater {
                        model: wk.modelData
                        delegate: Rectangle {
                            required property var modelData
                            width: 9
                            height: 9
                            radius: 2
                            color: g.cell(modelData)
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 2
            Row {
                spacing: 6
                DashText {
                    id: total
                    st: g.st
                    text: g.d.totalYear !== undefined ? g.d.totalYear : "–"
                    color: g.st.mint
                    font.family: g.st.display
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    renderType: Text.QtRendering
                }
                DashText {
                    anchors.baseline: total.baseline
                    st: g.st
                    text: "this year"
                    color: g.st.ink3
                    font.pixelSize: 11
                }
            }
            Repeater {
                model: [
                    { n: g.d.longestStreak, label: "day streak (best)" },
                    { n: g.d.repos, label: "repos" },
                    { n: g.d.stars, label: g.d.stars === 1 ? "star" : "stars" },
                    { n: g.d.followers, label: g.d.followers === 1 ? "follower" : "followers" }
                ]
                delegate: Row {
                    id: stat
                    required property var modelData
                    spacing: 6
                    DashText {
                        id: num
                        st: g.st
                        text: stat.modelData.n !== undefined ? stat.modelData.n : "–"
                        font.family: g.st.display
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }
                    DashText {
                        anchors.baseline: num.baseline
                        st: g.st
                        text: stat.modelData.label
                        color: g.st.ink3
                        font.pixelSize: 11
                    }
                }
            }
        }
    }

    DashText {
        Layout.topMargin: 2
        st: g.st
        visible: (g.d.recent || []).length > 0
        text: "Recent commits"
        color: g.st.ink3
        font.pixelSize: 10
    }
    Repeater {
        model: g.d.recent || []
        delegate: RowLayout {
            id: c
            required property var modelData
            Layout.fillWidth: true
            spacing: 10
            DashText {
                Layout.preferredWidth: 76
                st: g.st
                text: c.modelData.repo
                color: g.st.mint
                font.pixelSize: 11
            }
            DashText {
                Layout.fillWidth: true
                st: g.st
                text: c.modelData.message
                color: g.st.ink2
                font.pixelSize: 11
            }
            DashText {
                st: g.st
                text: g.ago(c.modelData.date)
                color: g.st.ink3
                font.pixelSize: 10
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: g.d.syncedAt !== undefined
        DashText {
            st: g.st
            text: (g.d.commits || 0) + " commits · " + (g.d.prs || 0) + " PRs · " + (g.d.issues || 0) + " issues"
            color: g.st.ink3
            font.pixelSize: 10
        }
        Item { Layout.fillWidth: true }
        DashText {
            st: g.st
            text: g.d.syncedAt ? "synced " + g.agoSec(g.d.syncedAt) + " ago" : ""
            color: g.st.ink3
            font.pixelSize: 10
        }
    }
}
