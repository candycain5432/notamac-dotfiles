import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import qs.services
import qs.ui.topbar.notch.parts

// System tab of the expanded island: CPU load over the last ~80 s, memory
// with the apps using the most, then storage, network and battery.
RowLayout {
    id: root

    spacing: 10

    readonly property color cpuColor: "#0A84FF"
    readonly property color memColor: ResourcesState.memoryPercent >= 93 ? "#FF453A"
                                    : ResourcesState.memoryPercent >= 85 ? "#FF9F0A"
                                    : "#BF5AF2"

    Component.onCompleted: ResourcesState.topMemoryWatchers++
    Component.onDestruction: ResourcesState.topMemoryWatchers--

    function speed(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " " + I18n.tr("Mo/s")
        if (bps >= 1024) return Math.round(bps / 1024) + " " + I18n.tr("Ko/s")
        return Math.round(bps) + " " + I18n.tr("o/s")
    }
    function size(mb) {
        return mb >= 1024 ? (mb / 1024).toFixed(1) + " " + I18n.tr("Gio")
                          : Math.round(mb) + " " + I18n.tr("Mio")
    }
    // CPU temperatures stay in °C, as everywhere they are discussed.
    function tempText(c) { return Math.round(c) + "°C" }
    // "Intel(R) Core(TM) i5-8259U CPU @ 2.30GHz" → "Intel Core i5-8259U"
    function cpuModel(s) {
        return (s || "").replace(/\((R|TM|tm|r)\)/g, "").replace(/\s*@.*$/, "")
                        .replace(/\s+(CPU|Processor|\d+-Core Processor)\b/gi, "").replace(/\s+/g, " ").trim()
    }

    // Process names (/proc comm) → what people call the app, and its icon.
    readonly property var appNames: ({
        "qs": "Lickintosh", "quickshell": "Lickintosh",
        "claude-desktop": "Claude", "claude": "Claude Code",
        "tiny-dfr": "Touch Bar", "Hyprland": "Hyprland", "Xwayland": "Xwayland",
        "pipewire": "PipeWire", "wireplumber": "WirePlumber", "pipewire-pulse": "PipeWire",
        "hyprpolkitagent": "Polkit", "firefox": "Firefox", "chromium": "Chromium",
        "spotify": "Spotify", "freetube": "FreeTube", "godot": "Godot", "kdenlive": "Kdenlive",
        "kicad": "KiCad", "arduino-ide": "Arduino IDE", "steam": "Steam", "steamwebhelper": "Steam",
        "nautilus": "Files", "code": "VS Code", "syncthing": "Syncthing", "obs": "OBS Studio",
        "mpv": "mpv", "kitty": "kitty", "Discord": "Discord", "discord": "Discord"
    })
    readonly property var appIcons: ({
        "steamwebhelper": "steam", "pipewire-pulse": "pipewire", "Discord": "discord"
    })
    function appIcon(comm) {
        var n = root.appIcons[comm] || comm
        return Quickshell.iconPath(n, true) || Quickshell.iconPath(n.toLowerCase(), true) || ""
    }
    readonly property var apps: {
        var by = {}, out = []
        var list = ResourcesState.topMemory
        for (var i = 0; i < list.length; i++) {
            var name = root.appNames[list[i].name] || list[i].name
            if (!by[name]) { by[name] = { name: name, comm: list[i].name, mb: 0 }; out.push(by[name]) }
            by[name].mb += list[i].mb
        }
        out.sort(function(a, b) { return b.mb - a.mb })
        return out.slice(0, 3)
    }

    function openMonitor() {
        var e = DesktopEntries.byId("org.gnome.SystemMonitor")
        if (e) e.execute()
        else Quickshell.execDetached(["kitty", "btop"])
        NotchState.close()
    }

    // ── CPU ──────────────────────────────────────────────────────
    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 270

        IText {
            id: cpuTitle
            x: 16
            y: 13
            text: I18n.tr("CPU")
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: cpuTitle.verticalCenter
            spacing: 3
            visible: ResourcesState.cpuTempAvailable
            readonly property color tc: ResourcesState.cpuTempC >= 85 ? "#FF453A"
                                      : ResourcesState.cpuTempC >= 70 ? "#FF9F0A" : "#8E8E93"
            Glyph { anchors.verticalCenter: parent.verticalCenter; icon: "notch/thermometer.svg"; size: 12; tint: parent.tc }
            IText { rounded: true; text: root.tempText(ResourcesState.cpuTempC); color: parent.tc; font.pixelSize: 12 }
        }

        IText {
            id: cpuPct
            x: 15
            y: 31
            display: true
            text: Math.round(ResourcesState.cpuPercent)
            font.pixelSize: 30
            font.weight: Font.Bold
        }
        IText {
            anchors.left: cpuPct.right
            anchors.leftMargin: 1
            anchors.baseline: cpuPct.baseline
            display: true
            text: "%"
            color: "#8E8E93"
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
        IText {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.baseline: cpuPct.baseline
            width: Math.min(implicitWidth, parent.width - cpuPct.x - cpuPct.width - 48)
            horizontalAlignment: Text.AlignRight
            text: root.cpuModel(ResourcesState.cpuName)
            color: "#6C6C70"
            font.pixelSize: 11
        }

        AreaChart {
            x: 16
            y: 86
            width: parent.width - 32
            height: parent.height - y - 14
            values: ResourcesState.cpuHistory
            color: root.cpuColor
        }
    }

    // ── Memory ───────────────────────────────────────────────────
    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 270

        IText {
            id: memTitle
            x: 16
            y: 13
            text: I18n.tr("Mémoire")
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        IText {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: memTitle.verticalCenter
            rounded: true
            text: ResourcesState.memoryUsedGb.toFixed(1) + " / " + ResourcesState.memoryTotalGb.toFixed(1) + " " + I18n.tr("Gio")
            color: "#8E8E93"
            font.pixelSize: 12
        }

        IText {
            id: memPct
            x: 15
            y: 31
            display: true
            text: Math.round(ResourcesState.memoryPercent)
            font.pixelSize: 30
            font.weight: Font.Bold
        }
        IText {
            id: memPctSign
            anchors.left: memPct.right
            anchors.leftMargin: 1
            anchors.baseline: memPct.baseline
            display: true
            text: "%"
            color: "#8E8E93"
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
        Meter {
            anchors.left: memPctSign.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: memPct.verticalCenter
            anchors.verticalCenterOffset: 2
            height: 8
            value: ResourcesState.memoryPercent / 100
            color: root.memColor
        }

        Column {
            x: 8
            y: 78
            width: parent.width - 16

            Repeater {
                model: root.apps

                delegate: Item {
                    id: app
                    required property var modelData
                    readonly property string iconSrc: root.appIcon(app.modelData.comm)

                    width: parent.width
                    height: 24

                    // Share of all memory, drawn behind the row.
                    Rectangle {
                        height: parent.height - 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(radius * 2, parent.width * Math.min(1, app.modelData.mb / Math.max(1, ResourcesState.memoryTotalGb * 1024)))
                        radius: 7
                        color: Qt.rgba(root.memColor.r, root.memColor.g, root.memColor.b, 0.16)
                        Behavior on width { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                    }

                    Item {
                        id: appIco
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16

                        AppImage {
                            anchors.fill: parent
                            visible: app.iconSrc !== ""
                            iconRef: app.iconSrc
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: app.iconSrc === ""
                            radius: 4
                            color: "#3A3A3C"
                            IText {
                                anchors.centerIn: parent
                                rounded: true
                                text: app.modelData.name.charAt(0).toUpperCase()
                                color: "#D1D1D6"
                                font.pixelSize: 10
                                font.weight: Font.Bold
                            }
                        }
                    }

                    IText {
                        anchors.left: appIco.right
                        anchors.leftMargin: 8
                        anchors.right: appSize.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: app.modelData.name
                        color: "#E5E5EA"
                        font.pixelSize: 12
                    }
                    IText {
                        id: appSize
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        rounded: true
                        text: root.size(app.modelData.mb)
                        color: "#8E8E93"
                        font.pixelSize: 12
                    }
                }
            }
        }

        // Opens GNOME System Monitor (btop in kitty if it's missing).
        Item {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 9
            width: allRow.width
            height: 18

            Row {
                id: allRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                IText {
                    text: I18n.tr("Tous les processus")
                    color: allMa.containsMouse ? "#FFFFFF" : "#8E8E93"
                    font.pixelSize: 11
                }
                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "notch/chevron-down.svg"
                    rotation: -90
                    size: 11
                    tint: allMa.containsMouse ? "#FFFFFF" : "#8E8E93"
                }
            }
            MouseArea {
                id: allMa
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openMonitor()
            }
        }
    }

    // ── Storage / network / battery ──────────────────────────────
    component StatRow: Item {
        id: row

        property string icon: ""
        property color tint: "#FFFFFF"
        property string name: ""
        property string note: ""
        property string value: ""
        property real progress: -1
        property string down: ""
        property string up: ""

        width: parent ? parent.width : 0
        height: 32

        Rectangle {
            id: tile
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            radius: 9
            color: Qt.rgba(row.tint.r, row.tint.g, row.tint.b, 0.18)
            Behavior on color { ColorAnimation { duration: 300 } }

            Glyph {
                anchors.centerIn: parent
                icon: row.icon
                size: 15
                tint: row.tint
            }
        }

        IText {
            id: nm
            x: tile.width + 11
            y: 0
            text: row.name
            font.pixelSize: 13
            font.weight: Font.Medium
        }
        IText {
            anchors.left: nm.right
            anchors.leftMargin: 6
            anchors.baseline: nm.baseline
            visible: row.note !== ""
            rounded: true
            text: row.note
            color: "#6C6C70"
            font.pixelSize: 11
        }
        IText {
            anchors.right: parent.right
            anchors.baseline: nm.baseline
            rounded: true
            text: row.value
            color: "#8E8E93"
            font.pixelSize: 12
        }

        Meter {
            visible: row.progress >= 0
            x: nm.x
            y: 22
            width: parent.width - x
            height: 5
            value: row.progress
            color: row.tint
        }

        Row {
            visible: row.down !== ""
            x: nm.x
            y: 18
            spacing: 12
            IText { rounded: true; text: "↓ " + row.down; color: "#32D74B"; font.pixelSize: 12 }
            IText { rounded: true; text: "↑ " + row.up; color: "#FF9F0A"; font.pixelSize: 12 }
        }
    }

    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 232

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 18

            StatRow {
                icon: "notch/hard-drive.svg"
                tint: ResourcesState.storagePercent >= 95 ? "#FF453A"
                    : ResourcesState.storagePercent >= 85 ? "#FF9F0A" : "#64D2FF"
                name: I18n.tr("Stockage")
                value: Math.round(ResourcesState.storageUsedGb) + " / " + Math.round(ResourcesState.storageTotalGb) + " " + I18n.tr("Gio")
                progress: ResourcesState.storagePercent / 100
            }

            StatRow {
                icon: "notch/globe.svg"
                tint: "#7D7AFF"
                name: I18n.tr("Réseau")
                down: root.speed(ResourcesState.netDownBps)
                up: root.speed(ResourcesState.netUpBps)
            }

            StatRow {
                readonly property var dev: UPower.displayDevice
                readonly property real watts: dev && typeof dev.changeRate === "number" ? Math.abs(dev.changeRate) : 0
                visible: NotchState.hasBattery
                icon: NotchState.batteryCharging ? "notch/battery-charging.svg" : "notch/battery.svg"
                tint: NotchState.batteryCharging ? "#32D74B"
                    : NotchState.batteryPercent <= 20 ? "#FF453A" : "#32D74B"
                name: I18n.tr("Batterie")
                note: watts >= 0.1 ? watts.toFixed(1) + " W" : ""
                value: Math.round(NotchState.batteryPercent) + "%"
                progress: NotchState.batteryPercent / 100
            }
        }
    }
}
