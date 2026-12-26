import QtQuick
import QtQuick.Layouts
import qs.services
import qs.ui.topbar.notch.parts

// Sync tab of the expanded island: dotfiles to save or get, the other
// computers and Syncthing's folders, and the last saves.
RowLayout {
    id: root

    spacing: 10

    readonly property color green: "#32D74B"
    readonly property color orange: "#FF9F0A"
    readonly property color blue: "#0A84FF"
    readonly property color gray: "#8E8E93"

    readonly property var repo: SyncState.repo
    readonly property bool failed: SyncState.report.ok === false && !SyncState.busy
    readonly property bool stuck: root.repo !== null && root.repo.unfinished === true
    readonly property bool canSave: root.repo !== null && !root.stuck && SyncState.toSave + SyncState.toPush > 0
    readonly property bool canGet: root.repo !== null && !root.stuck && SyncState.toGet > 0

    // Saving publishes to GitHub, so it asks first.
    property bool armed: false
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = false }

    Component.onCompleted: SyncState.watchers++
    Component.onDestruction: SyncState.watchers--

    // ── Dotfiles ─────────────────────────────────────────────────
    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 300

        IText {
            id: dotTitle
            x: 16
            y: 13
            text: "Dotfiles"
            font.weight: Font.DemiBold
        }
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: dotTitle.verticalCenter
            visible: root.repo !== null
            icon: "notch/refresh-cw.svg"
            size: 22
            iconSize: 11
            tint: root.gray
            fill: Qt.rgba(1, 1, 1, 0.07)
            enabledBtn: !SyncState.checking && !SyncState.busy
            onClicked: { SyncState.dismiss(); SyncState.fetch() }
        }

        component Count: Row {
            id: cnt
            property int n: 0
            property string label: ""
            property color tint: "#FFFFFF"
            spacing: 6
            IText {
                id: big
                display: true
                text: cnt.n
                color: cnt.tint
                font.pixelSize: 30
                font.weight: Font.Bold
            }
            IText {
                anchors.baseline: big.baseline
                text: cnt.label
                color: "#8E8E93"
                font.pixelSize: 12
            }
        }

        Row {
            id: counts
            x: 15
            y: 31
            spacing: 18
            visible: root.canGet || SyncState.toSave > 0
            Count { visible: root.canGet; n: SyncState.toGet; label: I18n.tr("à récupérer"); tint: "#64B5FF" }
            Count { visible: SyncState.toSave > 0; n: SyncState.toSave; label: I18n.tr("à enregistrer") }
        }
        Row {
            x: 16
            y: 38
            spacing: 8
            visible: SyncState.ready && !counts.visible
            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                icon: root.repo === null || root.stuck || SyncState.toPush > 0 ? "notch/alert-triangle.svg" : "notch/check-circle.svg"
                tint: root.repo === null || root.stuck || SyncState.toPush > 0 ? root.orange : root.green
                size: 18
            }
            IText {
                anchors.verticalCenter: parent.verticalCenter
                display: true
                text: root.repo === null ? I18n.tr("Aucun dépôt trouvé")
                    : root.stuck ? I18n.tr("Fusion à terminer")
                    : SyncState.toPush > 0 ? I18n.tr("Pas encore sur GitHub")
                    : I18n.tr("À jour")
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }
        }

        // What there is to get, then what there is to save.
        readonly property var rows: {
            if (!root.repo) return []
            var out = root.repo.incoming.map(function(c) { return { mark: "↓", tint: "#64B5FF", name: c.text, note: clock.ago(c.at) } })
            root.repo.files.forEach(function(f) {
                out.push({ mark: f.code === "D" ? "−" : f.code === "A" ? "+" : "·",
                           tint: f.code === "D" ? "#FF6961" : f.code === "A" ? "#32D74B" : "#8E8E93", name: f.name, note: f.group })
            })
            var total = root.repo.behind + root.repo.count
            return total <= 3 ? out.slice(0, 3)
                 : out.slice(0, 2).concat([{ mark: "", tint: "#8E8E93", name: I18n.tr("+ %1 autres").replace("%1", total - 2), note: "", quiet: true }])
        }
        QtObject {
            id: clock
            function ago(t) { return MaintenanceState.agoFrom(SyncState.nowSec, t) }
        }

        Column {
            x: 16
            y: 74
            width: parent.width - 32
            visible: !root.failed

            Repeater {
                model: parent.parent.rows
                delegate: Item {
                    id: line
                    required property var modelData
                    width: parent.width
                    height: 20
                    IText {
                        id: mark
                        width: line.modelData.quiet ? 0 : 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: line.modelData.mark
                        color: line.modelData.tint
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }
                    IText {
                        anchors.left: mark.right
                        anchors.right: note.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: line.modelData.name
                        color: line.modelData.quiet ? "#8E8E93" : "#E5E5EA"
                        font.pixelSize: 12
                    }
                    IText {
                        id: note
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 90)
                        text: line.modelData.note
                        color: "#6C6C70"
                        font.pixelSize: 11
                    }
                }
            }
        }

        // What went wrong, in place of the list.
        IText {
            x: 16
            y: 74
            width: parent.width - 32
            visible: root.failed
            text: SyncState.message
            color: root.orange
            font.pixelSize: 12
            wrapMode: Text.Wrap
            maximumLineCount: 4
        }

        IText {
            x: 16
            anchors.verticalCenter: buttons.verticalCenter
            width: parent.width - 44 - buttons.width
            text: root.failed ? ""
                : SyncState.message !== "" ? SyncState.message
                : SyncState.checking ? I18n.tr("Vérification…")
                : SyncState.offline ? I18n.tr("Hors ligne")
                : root.repo && root.repo.fetchedAt > 0 ? I18n.tr("Vérifié %1").replace("%1", clock.ago(root.repo.fetchedAt))
                : ""
            color: SyncState.report.ok === true && !SyncState.busy ? root.green : "#6C6C70"
            font.pixelSize: 11
        }
        Row {
            id: buttons
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            height: 26
            spacing: 6
            opacity: SyncState.busy ? 0.4 : 1
            enabled: !SyncState.busy

            PillButton {
                visible: root.stuck || root.failed
                text: I18n.tr("Terminal")
                h: 26
                onClicked: { SyncState.openTerminal(); NotchState.close() }
            }
            PillButton {
                visible: root.canGet
                text: I18n.tr("Récupérer")
                fill: root.canSave ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(root.blue.r, root.blue.g, root.blue.b, 0.55)
                bold: true
                h: 26
                onClicked: SyncState.start("pull")
            }
            PillButton {
                visible: root.canSave
                text: root.armed ? I18n.tr("Sûr ?") : I18n.tr("Enregistrer")
                fill: Qt.rgba(root.blue.r, root.blue.g, root.blue.b, root.armed ? 0.9 : 0.55)
                bold: true
                h: 26
                onClicked: {
                    if (!root.armed) { root.armed = true; disarm.restart(); return }
                    root.armed = false
                    SyncState.start("save")
                }
            }
        }
    }

    // ── Other computers ──────────────────────────────────────────
    Card {
        id: devCard
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 246

        readonly property var sync: SyncState.sync

        IText {
            x: 16
            y: 13
            text: I18n.tr("Appareils")
            font.weight: Font.DemiBold
        }

        Column {
            x: 14
            y: 40
            width: parent.width - 28
            spacing: 8
            visible: devCard.sync !== null && devCard.sync.running

            Repeater {
                model: devCard.sync ? devCard.sync.devices.slice(0, 2) : []
                delegate: Item {
                    id: dev
                    required property var modelData
                    readonly property color tint: dev.modelData.online ? root.green : root.gray
                    width: parent.width
                    height: 34

                    Rectangle {
                        id: devTile
                        width: 30
                        height: 30
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.rgba(dev.tint.r, dev.tint.g, dev.tint.b, 0.18)
                        Glyph { anchors.centerIn: parent; icon: "notch/monitor.svg"; size: 15; tint: dev.tint }
                    }
                    Column {
                        x: devTile.width + 10
                        width: parent.width - x - (term.visible ? term.width + 6 : 0)
                        anchors.verticalCenter: parent.verticalCenter
                        IText { width: parent.width; text: dev.modelData.name; font.weight: Font.Medium }
                        IText {
                            width: parent.width
                            text: dev.modelData.paused ? I18n.tr("En pause")
                                : dev.modelData.online ? (dev.modelData.near ? I18n.tr("En ligne, même réseau") : I18n.tr("En ligne"))
                                : dev.modelData.seen > 0 ? I18n.tr("Vu %1").replace("%1", MaintenanceState.agoFrom(SyncState.nowSec, dev.modelData.seen))
                                : I18n.tr("Hors ligne")
                            color: root.gray
                            font.pixelSize: 11
                        }
                    }
                    IconButton {
                        id: term
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: dev.modelData.ssh !== "" && dev.modelData.online && dev.modelData.near
                        icon: "notch/terminal.svg"
                        size: 26
                        iconSize: 12
                        onClicked: { SyncState.ssh(dev.modelData.ssh); NotchState.close() }
                    }
                }
            }

            Repeater {
                model: devCard.sync ? devCard.sync.folders.slice(0, devCard.sync.devices.length > 1 ? 2 : 4) : []
                delegate: Item {
                    id: fold
                    required property var modelData
                    readonly property var f: fold.modelData
                    readonly property bool bad: f.error || f.conflicts > 0
                    readonly property bool moving: f.state === "syncing" || f.state === "scanning" || f.need > 0
                    width: parent.width
                    height: 18

                    Glyph {
                        id: foldIcon
                        x: 8
                        anchors.verticalCenter: parent.verticalCenter
                        icon: fold.bad ? "notch/alert-triangle.svg" : fold.f.paused ? "notch/pause.svg"
                            : fold.moving || fold.f.left > 0 ? "notch/refresh-cw.svg" : "notch/check.svg"
                        tint: fold.bad ? root.orange : fold.f.paused || fold.moving || fold.f.left > 0 ? root.gray : root.green
                        size: 13
                    }
                    IText {
                        anchors.left: parent.left
                        anchors.leftMargin: 40
                        anchors.right: foldState.left
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: fold.f.name
                        color: "#E5E5EA"
                        font.pixelSize: 12
                    }
                    IText {
                        id: foldState
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: fold.f.conflicts > 0 ? I18n.tr("%1 en conflit").replace("%1", fold.f.conflicts)
                            : fold.f.error ? I18n.tr("Erreur")
                            : fold.f.paused ? I18n.tr("En pause")
                            : fold.moving ? I18n.tr("Synchronisation…")
                            : fold.f.left > 0 ? I18n.tr("À envoyer")
                            : I18n.tr("Synchronisé")
                        color: fold.bad ? root.orange : root.gray
                        font.pixelSize: 11
                    }
                }
            }
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 10
            visible: SyncState.ready && (devCard.sync === null || !devCard.sync.running)
            IText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: devCard.sync === null ? I18n.tr("Syncthing n'est pas installé") : I18n.tr("Syncthing est arrêté")
                color: root.gray
                font.pixelSize: 12
            }
            PillButton {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: devCard.sync !== null
                text: I18n.tr("Démarrer")
                h: 26
                onClicked: SyncState.startSyncthing()
            }
        }
    }

    // ── Last saves ───────────────────────────────────────────────
    Card {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 226

        IText {
            x: 16
            y: 13
            text: I18n.tr("Derniers enregistrements")
            font.weight: Font.DemiBold
        }
        Column {
            x: 16
            y: 40
            width: parent.width - 32
            Repeater {
                model: root.repo ? root.repo.recent.slice(0, 5) : []
                delegate: Item {
                    id: rec
                    required property var modelData
                    width: parent.width
                    height: 25
                    IText {
                        anchors.left: parent.left
                        anchors.right: recAt.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        // dots writes "Update hypr, kitty": what changed is enough.
                        text: rec.modelData.text.replace(/^Update (?=\S)/, "")
                        color: "#E5E5EA"
                        font.pixelSize: 12
                    }
                    IText {
                        id: recAt
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        rounded: true
                        text: MaintenanceState.shortFrom(SyncState.nowSec, rec.modelData.at)
                        color: "#6C6C70"
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
