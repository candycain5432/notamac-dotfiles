import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Pending updates: how far behind the official repos and the AUR this machine is,
// plus the notable ones (kernel, NVIDIA driver, Mesa, Hyprland…).
// Data comes from tools/dashboard-updates.py (checkupdates + paru/yay -Qua),
// cached in ~/.cache/lickintosh/dashboard-updates.json so it shows instantly at
// login. Full check every 30 min; quick recount whenever pacman changes the
// installed packages, so the numbers drop as soon as an upgrade finishes.
ColumnLayout {
    id: u
    property var st
    spacing: 8

    property var d: ({})
    property real nowSec: Date.now() / 1000
    property string pkgStamp: ""
    property bool pacmanBusy: false
    property bool fullCheck: false
    property bool _again: false

    readonly property string tool: Quickshell.shellDir + "/tools/dashboard-updates.py"
    readonly property int interval: 30 * 60
    readonly property bool behind: (u.d.repo || 0) + (u.d.aur || 0) > 0

    function run(local) {
        if (check.running) { if (local) u._again = true; return }
        u.fullCheck = !local
        check.command = ["python3", "-I", u.tool].concat(local ? ["--local"] : [])
        check.running = true
    }
    function stale() {
        return !u.d.checkedAt || u.nowSec - u.d.checkedAt >= u.interval
    }
    function agoSec(sec) {
        var s = Math.max(0, u.nowSec - sec)
        if (s < 60) return "just now"
        if (s < 3600) return Math.round(s / 60) + " min ago"
        if (s < 86400) return Math.round(s / 3600) + " h ago"
        return Math.round(s / 86400) + " d ago"
    }
    function upgrade() {
        var cmd = u.d.helper || "sudo pacman -Syu"
        Quickshell.execDetached(["kitty", "--title", "System update", "sh", "-c",
            cmd + "; echo; printf 'Done. Press Enter to close. '; read _"])
    }

    // Last result, read once; fresh results arrive on the checker's stdout.
    FileView {
        path: Quickshell.env("HOME") + "/.cache/lickintosh/dashboard-updates.json"
        onLoaded: {
            try { u.d = JSON.parse(text()) } catch (e) {}
            if (u.stale()) u.run(false)
        }
        onLoadFailed: function(error) { u.run(false) }
    }
    Process {
        id: check
        stdout: StdioCollector {
            onStreamFinished: {
                try { u.d = JSON.parse(text) } catch (e) {}
            }
        }
        onExited: if (u._again) { u._again = false; u.run(true) }
    }

    // /var/lib/pacman/local changes whenever a package is installed, removed or
    // upgraded; db.lck exists while pacman is busy, so wait for it to finish.
    Process {
        id: stamp
        command: ["sh", "-c", "stat -c %Y /var/lib/pacman/local 2>/dev/null; [ -e /var/lib/pacman/db.lck ] && echo lock; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = text.trim().split("\n")
                u.pacmanBusy = lines.indexOf("lock") >= 0
                if (u.pacmanBusy || lines[0] === "") return
                if (u.pkgStamp !== "" && lines[0] !== u.pkgStamp) u.run(true)
                u.pkgStamp = lines[0]
            }
        }
    }
    Timer {
        interval: 15000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!stamp.running) stamp.running = true
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            u.nowSec = Date.now() / 1000
            if (u.stale()) u.run(false)
        }
    }

    DashHeader {
        Layout.fillWidth: true
        st: u.st
        title: "Updates"
        trailing: u.pacmanBusy ? "pacman running…"
            : check.running && u.fullCheck ? "checking…"
            : u.d.error ? "offline" : ""
    }

    DashText {
        visible: u.d.hasPacman === false
        st: u.st
        text: "No pacman on this machine."
        color: u.st.ink3
        font.pixelSize: 11
    }

    RowLayout {
        Layout.fillWidth: true
        visible: u.d.hasPacman !== false
        spacing: 28

        Repeater {
            model: [
                { n: u.d.repo, label: "official repos", none: "can't check" },
                { n: u.d.aur, label: "AUR", none: "no paru / yay" }
            ]
            delegate: Column {
                id: tile
                required property var modelData
                readonly property bool known: tile.modelData.n !== undefined && tile.modelData.n !== null
                spacing: 0
                DashText {
                    st: u.st
                    text: tile.known ? tile.modelData.n : "–"
                    color: tile.known && tile.modelData.n > 0 ? u.st.mint : u.st.ink
                    font.family: u.st.display
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    renderType: Text.QtRendering
                }
                DashText {
                    st: u.st
                    text: !tile.known && u.d.checkedAt ? tile.modelData.none : tile.modelData.label
                    color: u.st.ink3
                    font.pixelSize: 11
                }
            }
        }
        Item { Layout.fillWidth: true }
        DashText {
            Layout.alignment: Qt.AlignBottom
            visible: u.d.repo === 0 && (u.d.aur === 0 || u.d.aur === null)
            st: u.st
            text: "Up to date"
            color: u.st.ink2
            font.pixelSize: 11
        }
    }

    // Kernel, driver and desktop updates, by name.
    Repeater {
        model: u.d.notable || []
        delegate: RowLayout {
            id: row
            required property var modelData
            Layout.fillWidth: true
            spacing: 10
            DashText {
                Layout.preferredWidth: 104
                st: u.st
                text: row.modelData.name
                color: u.st.mint
                font.pixelSize: 11
            }
            DashText {
                Layout.fillWidth: true
                st: u.st
                text: row.modelData.old + "  →  " + row.modelData.new
                color: u.st.ink2
                font.pixelSize: 11
            }
            DashText {
                visible: row.modelData.aur
                st: u.st
                text: "AUR"
                color: u.st.ink3
                font.pixelSize: 10
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: u.d.hasPacman !== false
        spacing: 4
        DashText {
            Layout.fillWidth: true
            st: u.st
            text: (u.d.syncedAt ? "checked " + u.agoSec(u.d.syncedAt) : "not checked yet")
                + (u.d.kernel ? " · reboot after updating" : "")
            color: u.st.ink3
            font.pixelSize: 10
        }
        DashIconButton {
            st: u.st
            icon: "notch/refresh-cw.svg"
            size: 12
            enabled: !check.running
            onClicked: u.run(false)
        }
        DashText {
            id: updateBtn
            visible: u.behind
            st: u.st
            text: "Update"
            color: updMa.containsMouse ? u.st.mint : u.st.ink
            font.pixelSize: 11
            font.weight: Font.DemiBold
            MouseArea {
                id: updMa
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: u.upgrade()
            }
        }
    }
}
