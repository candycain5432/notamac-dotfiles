import QtQuick
import QtQuick.Layouts
import qs.services
import qs.ui.topbar.notch.parts

// Maintenance tab of the expanded island: pending updates, caches that can be
// cleared, and what else needs looking after.
RowLayout {
    id: root

    spacing: 10

    readonly property color green: "#32D74B"
    readonly property color orange: "#FF9F0A"
    readonly property color blue: "#0A84FF"

    // What waits for a second click: "all", a cache id, or "".
    property string armed: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    function press(what) {
        if (MaintenanceState.busy) return
        if (root.armed !== what) { root.armed = what; disarm.restart(); return }
        root.armed = ""
        if (what === "all") MaintenanceState.clearEveryday()
        else MaintenanceState.clear([what])
    }

    readonly property var cacheNames: ({
        "packages": I18n.tr("Anciens paquets"),
        "aur": I18n.tr("Compilations AUR"),
        "python": I18n.tr("Paquets Python"),
        "misc": I18n.tr("Miniatures et Go"),
        "kdenlive": I18n.tr("Proxys Kdenlive")
    })

    Component.onCompleted: MaintenanceState.watchers++
    Component.onDestruction: MaintenanceState.watchers--

    // ── Updates ──────────────────────────────────────────────────
    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 250

        IText {
            id: updTitle
            x: 16
            y: 13
            text: I18n.tr("Mises à jour")
            font.weight: Font.DemiBold
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: updTitle.verticalCenter
            icon: "notch/refresh-cw.svg"
            size: 22
            iconSize: 11
            tint: "#8E8E93"
            fill: Qt.rgba(1, 1, 1, 0.07)
            enabledBtn: !MaintenanceState.checking
            onClicked: MaintenanceState.checkUpdates(false)
        }

        IText {
            id: updCount
            x: 15
            y: 31
            display: true
            text: MaintenanceState.updatesKnown ? MaintenanceState.updateCount : "–"
            font.pixelSize: 30
            font.weight: Font.Bold
        }
        IText {
            anchors.left: updCount.right
            anchors.leftMargin: 7
            anchors.right: updBtn.visible ? updBtn.left : parent.right
            anchors.rightMargin: 8
            anchors.baseline: updCount.baseline
            text: MaintenanceState.updateCount === 0 ? (MaintenanceState.updatesKnown ? I18n.tr("À jour") : "")
                : MaintenanceState.aurCount === 0 ? I18n.tr("Système").toLowerCase()
                : MaintenanceState.repoCount === 0 ? "AUR"
                : MaintenanceState.repoCount + " + " + MaintenanceState.aurCount + " AUR"
            color: "#8E8E93"
            font.pixelSize: 12
        }
        PillButton {
            id: updBtn
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: updCount.verticalCenter
            visible: MaintenanceState.updateCount > 0
            text: I18n.tr("Mettre à jour")
            fill: Qt.rgba(root.blue.r, root.blue.g, root.blue.b, 0.55)
            bold: true
            h: 26
            onClicked: { MaintenanceState.runUpdate(); NotchState.close() }
        }

        Column {
            x: 16
            y: 78
            width: parent.width - 32

            Repeater {
                model: MaintenanceState.updateList.slice(0, 3)
                delegate: Item {
                    id: upd
                    required property var modelData
                    width: parent.width
                    height: 22
                    IText {
                        anchors.left: parent.left
                        anchors.right: ver.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: upd.modelData.name
                        color: "#E5E5EA"
                        font.pixelSize: 12
                    }
                    IText {
                        id: ver
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 100)
                        rounded: true
                        text: upd.modelData.new.replace(/^\d+:/, "")
                        color: "#8E8E93"
                        font.pixelSize: 11
                    }
                }
            }
        }

        IText {
            x: 16
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 11
            width: parent.width - 32
            readonly property int more: MaintenanceState.updateCount - 3
            text: (more > 0 ? I18n.tr("+ %1 autres").replace("%1", more) + "  ·  " : "")
                + (MaintenanceState.checking ? I18n.tr("Vérification…")
                 : MaintenanceState.updates.error ? I18n.tr("Vérification impossible")
                 : MaintenanceState.updates.checkedAt ? I18n.tr("Vérifié %1").replace("%1", MaintenanceState.ago(MaintenanceState.updates.checkedAt))
                 : "")
            color: "#6C6C70"
            font.pixelSize: 11
        }
    }

    // ── Caches ───────────────────────────────────────────────────
    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 284

        IText {
            id: cacheTitle
            x: 16
            y: 13
            text: I18n.tr("Cache")
            font.weight: Font.DemiBold
        }
        IText {
            anchors.left: cacheTitle.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: cacheTitle.verticalCenter
            horizontalAlignment: Text.AlignRight
            text: MaintenanceState.message
            color: MaintenanceState.messageOk ? root.green : root.orange
            font.pixelSize: 11
        }

        IText {
            id: cacheSize
            x: 15
            y: 31
            display: true
            text: MaintenanceState.ready ? MaintenanceState.size(MaintenanceState.everydayBytes) : "–"
            font.pixelSize: 30
            font.weight: Font.Bold
        }
        PillButton {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: cacheSize.verticalCenter
            visible: MaintenanceState.busy || MaintenanceState.everydayBytes >= 1048576
            icon: MaintenanceState.busy || root.armed === "all" ? "" : "notch/trash-2.svg"
            text: MaintenanceState.busy ? I18n.tr("Nettoyage…")
                : root.armed === "all" ? I18n.tr("Sûr ?") : I18n.tr("Vider")
            fill: root.armed === "all" ? Qt.rgba(1, 0.27, 0.23, 0.6) : Qt.rgba(1, 1, 1, 0.12)
            bold: true
            h: 26
            onClicked: root.press("all")
        }

        Column {
            x: 8
            y: 72
            width: parent.width - 16

            Repeater {
                model: MaintenanceState.caches

                delegate: Item {
                    id: row
                    required property var modelData
                    readonly property bool apart: row.modelData.id === "kdenlive"
                    readonly property bool working: MaintenanceState.clearing.indexOf(row.modelData.id) !== -1
                    readonly property bool canClear: row.modelData.free > 0 && !MaintenanceState.busy
                    readonly property bool armed: root.armed === row.modelData.id

                    width: parent.width
                    height: 20
                    opacity: row.working ? 0.45 : 1

                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: Qt.rgba(1, 1, 1, rowMa.containsMouse && row.canClear ? 0.08 : 0)
                    }
                    // Not part of the total above.
                    Rectangle {
                        visible: row.apart
                        x: 8
                        width: parent.width - 16
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.1)
                    }
                    IText {
                        id: rowName
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.cacheNames[row.modelData.id] || row.modelData.id
                        color: row.apart ? "#8E8E93" : "#E5E5EA"
                        font.pixelSize: 12
                    }
                    IText {
                        anchors.left: rowName.right
                        anchors.leftMargin: 6
                        anchors.baseline: rowName.baseline
                        visible: row.modelData.total - row.modelData.free >= 1048576
                        rounded: true
                        text: I18n.tr("sur %1").replace("%1", MaintenanceState.size(row.modelData.total))
                        color: "#6C6C70"
                        font.pixelSize: 11
                    }
                    IText {
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        rounded: true
                        text: row.armed ? I18n.tr("Sûr ?")
                            : rowMa.containsMouse && row.canClear ? I18n.tr("Vider")
                            : MaintenanceState.size(row.modelData.free)
                        color: row.armed ? "#FF6961" : rowMa.containsMouse && row.canClear ? "#FFFFFF" : "#8E8E93"
                        font.pixelSize: 12
                    }
                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: row.canClear
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.press(row.modelData.id)
                    }
                }
            }
        }
    }

    // ── Upkeep ───────────────────────────────────────────────────
    component CareRow: Item {
        id: care

        property string icon: ""
        property color tint: root.green
        property string name: ""
        property string value: ""
        property bool link: false
        signal clicked()

        width: parent ? parent.width : 0
        height: 24

        Rectangle {
            id: tile
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 7
            color: Qt.rgba(care.tint.r, care.tint.g, care.tint.b, 0.18)
            Glyph { anchors.centerIn: parent; icon: care.icon; size: 12; tint: care.tint }
        }
        IText {
            anchors.left: tile.right
            anchors.leftMargin: 9
            anchors.right: val.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: care.name
            font.pixelSize: 12
            font.weight: Font.Medium
        }
        IText {
            id: val
            anchors.right: chev.visible ? chev.left : parent.right
            anchors.rightMargin: chev.visible ? 2 : 0
            anchors.verticalCenter: parent.verticalCenter
            rounded: true
            text: care.value
            color: careMa.containsMouse ? "#FFFFFF" : "#8E8E93"
            font.pixelSize: 12
        }
        Glyph {
            id: chev
            visible: care.link
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            icon: "notch/chevron-down.svg"
            rotation: -90
            size: 11
            tint: careMa.containsMouse ? "#FFFFFF" : "#8E8E93"
        }
        MouseArea {
            id: careMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: care.link
            cursorShape: Qt.PointingHandCursor
            onClicked: care.clicked()
        }
    }

    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 238

        Column {
            readonly property var st: MaintenanceState.status
            id: careCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            visible: MaintenanceState.ready

            CareRow {
                icon: "notch/power.svg"
                tint: MaintenanceState.rebootNeeded ? root.orange : root.green
                name: I18n.tr("Redémarrage")
                value: MaintenanceState.rebootNeeded ? I18n.tr("Nécessaire") : I18n.tr("Inutile")
            }
            CareRow {
                readonly property real t: careCol.st.lastUpdate || 0
                icon: "notch/clock.svg"
                tint: t > 0 && MaintenanceState.nowSec - t > 14 * 86400 ? root.orange : "#64D2FF"
                name: I18n.tr("Dernière mise à jour")
                value: t > 0 ? MaintenanceState.ago(t) : "–"
            }
            CareRow {
                visible: !!careCol.st.snapshots
                icon: "notch/camera.svg"
                tint: "#BF5AF2"
                name: I18n.tr("Dernier instantané")
                value: careCol.st.snapshots && careCol.st.snapshots.last ? MaintenanceState.ago(careCol.st.snapshots.last) : "–"
            }
            CareRow {
                icon: "notch/box.svg"
                tint: "#7D7AFF"
                name: I18n.tr("Paquets inutilisés")
                value: careCol.st.orphans || 0
                link: (careCol.st.orphans || 0) > 0
                onClicked: { MaintenanceState.reviewOrphans(); NotchState.close() }
            }
            CareRow {
                readonly property int n: (careCol.st.failed || []).length
                icon: n > 0 ? "notch/alert-triangle.svg" : "notch/check-circle.svg"
                tint: n > 0 ? "#FF453A" : root.green
                name: I18n.tr("Services en échec")
                value: n
                link: n > 0
                onClicked: { MaintenanceState.showFailed(); NotchState.close() }
            }
        }
    }
}
