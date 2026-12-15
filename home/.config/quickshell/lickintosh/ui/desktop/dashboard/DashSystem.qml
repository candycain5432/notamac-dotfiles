import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.services

// CPU / RAM / disk / temperature bars, network speed and uptime (ResourcesState).
ColumnLayout {
    id: s
    property var st
    spacing: 7

    property real uptimeSec: 0
    function rate(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " MB/s"
        return Math.round(bps / 1024) + " KB/s"
    }
    function uptime(sec) {
        var d = Math.floor(sec / 86400)
        var h = Math.floor(sec % 86400 / 3600)
        var m = Math.floor(sec % 3600 / 60)
        return (d > 0 ? d + " d " : "") + h + " h " + (m < 10 ? "0" : "") + m
    }

    Process {
        id: up
        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector { onStreamFinished: s.uptimeSec = parseFloat(text) || 0 }
    }
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!up.running) up.running = true
    }

    DashHeader {
        Layout.fillWidth: true
        st: s.st
        title: "System"
    }

    DashStatRow {
        Layout.fillWidth: true
        st: s.st
        label: "CPU"
        value: ResourcesState.cpuPercent / 100
        valueText: Math.round(ResourcesState.cpuPercent) + " %"
    }
    DashStatRow {
        Layout.fillWidth: true
        st: s.st
        label: "RAM"
        value: ResourcesState.memoryPercent / 100
        valueText: ResourcesState.memoryUsedGb.toFixed(1) + " / " + Math.round(ResourcesState.memoryTotalGb) + " GB"
    }
    DashStatRow {
        Layout.fillWidth: true
        st: s.st
        label: "Disk"
        value: ResourcesState.storagePercent / 100
        valueText: Math.round(ResourcesState.storagePercent) + " %"
    }
    DashStatRow {
        Layout.fillWidth: true
        visible: ResourcesState.cpuTempAvailable
        st: s.st
        label: "Temp"
        value: ResourcesState.cpuTempC / 100
        valueText: Math.round(ResourcesState.cpuTempC) + " °C"
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 1
        DashText {
            st: s.st
            text: "↓ " + s.rate(ResourcesState.netDownBps) + "    ↑ " + s.rate(ResourcesState.netUpBps)
            color: s.st.ink3
            font.pixelSize: 10
        }
        Item { Layout.fillWidth: true }
        DashText {
            st: s.st
            text: "Uptime " + s.uptime(s.uptimeSec)
            color: s.st.ink3
            font.pixelSize: 10
        }
    }
}
