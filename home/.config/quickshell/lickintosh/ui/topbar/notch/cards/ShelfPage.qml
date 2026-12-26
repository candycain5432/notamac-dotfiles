import QtQuick
import QtQuick.Layouts
import qs.services
import qs.ui.topbar.notch.parts

// Shelf tab of the expanded island: files parked on the notch to drag
// somewhere else, and the long-running jobs next to them.
RowLayout {
    id: root

    spacing: 10

    readonly property color green: "#32D74B"
    readonly property color orange: "#FF9F0A"
    readonly property color red: "#FF6961"
    readonly property color blue: "#0A84FF"
    readonly property color gray: "#8E8E93"

    Component.onCompleted: ShelfState.inspect()

    // Drags `items` out of the island as real files (see ShelfState.dragOut).
    component DragOut: Item {
        id: out
        property var items: []
        property Item picture: null
        property alias hovered: outMa.containsMouse
        signal clicked()

        MouseArea {
            id: outMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onPressed: {
                if (out.picture)
                    out.picture.grabToImage(function(r) { ShelfState.dragPicture(r.url) }, Qt.size(out.picture.width, out.picture.height))
            }
            onClicked: out.clicked()
        }
        DragHandler {
            id: outDrag
            target: null
            enabled: out.items.length > 0
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: if (active) ShelfState.dragOut(out.items, outDrag)
        }
    }

    // ── Shelf ────────────────────────────────────────────────────
    Card {
        id: shelf
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 500
        color: NotchState.dropping ? Qt.rgba(root.blue.r, root.blue.g, root.blue.b, 0.16) : Qt.rgba(1, 1, 1, 0.065)
        border.width: NotchState.dropping ? 2 : 0
        border.color: root.blue
        Behavior on color { ColorAnimation { duration: 140 } }

        readonly property bool empty: ShelfState.items.length === 0

        IText {
            id: shelfTitle
            x: 16
            y: 13
            text: I18n.tr("Étagère")
            font.weight: Font.DemiBold
        }
        IText {
            anchors.left: shelfTitle.right
            anchors.leftMargin: 7
            anchors.baseline: shelfTitle.baseline
            visible: !shelf.empty
            rounded: true
            text: ShelfState.items.length
            color: root.gray
            font.pixelSize: 12
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: shelfTitle.verticalCenter
            spacing: 6
            visible: !shelf.empty

            // Everything at once: drag this one.
            Item {
                visible: ShelfState.draggable.length > 1
                width: allPill.width
                height: 24
                Rectangle {
                    id: allPill
                    width: allRow.width + 22
                    height: 24
                    radius: 12
                    color: allDrag.hovered ? Qt.rgba(root.blue.r, root.blue.g, root.blue.b, 0.8) : Qt.rgba(root.blue.r, root.blue.g, root.blue.b, 0.55)
                    Row {
                        id: allRow
                        anchors.centerIn: parent
                        spacing: 5
                        Glyph { anchors.verticalCenter: parent.verticalCenter; icon: "notch/layers.svg"; size: 11 }
                        IText { text: I18n.tr("Tout glisser"); font.pixelSize: 11; font.weight: Font.DemiBold }
                    }
                }
                DragOut { id: allDrag; anchors.fill: parent; items: ShelfState.draggable; picture: allPill }
            }
            PillButton {
                visible: ShelfState.draggable.length > 0
                text: copied.running ? I18n.tr("Copié") : I18n.tr("Copier")
                fontSize: 11
                h: 24
                padX: 11
                onClicked: { ShelfState.copy(); copied.restart() }
                Timer { id: copied; interval: 1500 }
            }
            PillButton { text: I18n.tr("Vider"); fontSize: 11; h: 24; padX: 11; onClicked: ShelfState.clear() }
        }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 8
            spacing: 6
            visible: shelf.empty
            Glyph {
                anchors.horizontalCenter: parent.horizontalCenter
                icon: "notch/inbox.svg"
                size: 28
                tint: NotchState.dropping ? "#FFFFFF" : "#5A5A5E"
            }
            IText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: NotchState.dropping ? I18n.tr("Dépose ici") : I18n.tr("Glisse des fichiers sur la notch")
                color: NotchState.dropping ? "#FFFFFF" : "#D1D1D6"
                font.weight: Font.Medium
            }
            IText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.tr("Ils attendent ici, puis se glissent dans une autre app. Les originaux ne bougent pas.")
                color: root.gray
                font.pixelSize: 11
            }
        }

        ListView {
            id: tiles
            x: 10
            y: 44
            width: parent.width - 20
            height: parent.height - y - 8
            visible: !shelf.empty
            orientation: ListView.Horizontal
            interactive: false      // dragging is for the files; the wheel scrolls
            clip: true
            spacing: 4
            model: ShelfState.items
            Behavior on contentX { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            delegate: Item {
                id: tile
                required property var modelData
                readonly property bool missing: tile.modelData.type === "missing"
                readonly property bool isLink: tile.modelData.type === "link"
                readonly property string picture: tile.missing || tile.modelData.type !== "file" ? ""
                    : DesktopFiles.isImage(tile.modelData.name) ? ShelfState.urlOf(tile.modelData)
                    : ShelfState.thumbs[tile.modelData.path] || ""

                width: 84
                height: tiles.height

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: Qt.rgba(1, 1, 1, tileDrag.hovered || closeMa.containsMouse ? 0.08 : 0)
                }

                Item {
                    id: face
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 10
                    width: 58
                    height: 58
                    opacity: tile.missing ? 0.35 : 1

                    AppImage {
                        anchors.fill: parent
                        anchors.margins: 3
                        visible: !tile.isLink && thumb.status !== Image.Ready
                        iconRef: tile.isLink ? "" : DesktopFiles.iconPathFor(tile.modelData.name, tile.modelData.type === "dir")
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 5
                        visible: tile.isLink
                        radius: 12
                        color: "#2C2C2E"
                        Glyph { anchors.centerIn: parent; icon: "notch/link.svg"; size: 20; tint: "#64D2FF" }
                    }
                    Image {
                        id: thumb
                        anchors.fill: parent
                        source: tile.picture
                        sourceSize: Qt.size(160, 160)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        autoTransform: true
                    }
                }
                IText {
                    x: 4
                    y: 74
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    text: tile.modelData.name
                    color: tile.missing ? "#6C6C70" : "#E5E5EA"
                    elide: Text.ElideMiddle
                    font.pixelSize: 11
                }
                IText {
                    x: 4
                    y: 90
                    width: parent.width - 8
                    horizontalAlignment: Text.AlignHCenter
                    text: tile.missing ? I18n.tr("Introuvable")
                        : tile.isLink ? I18n.tr("Lien")
                        : tile.modelData.type === "dir" ? I18n.tr("Dossier")
                        : DesktopFiles.formatSize(tile.modelData.size)
                    color: tile.missing ? root.orange : "#6C6C70"
                    font.pixelSize: 10
                }

                DragOut {
                    id: tileDrag
                    anchors.fill: parent
                    items: tile.missing ? [] : [tile.modelData]
                    picture: face
                    onClicked: if (!tile.missing) { ShelfState.open(tile.modelData); NotchState.close() }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 4
                    width: 18
                    height: 18
                    radius: 9
                    visible: tileDrag.hovered || closeMa.containsMouse
                    color: closeMa.containsMouse ? "#636366" : "#48484A"
                    Glyph { anchors.centerIn: parent; icon: "notch/x.svg"; size: 10 }
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShelfState.remove(tile.modelData.path)
                    }
                }
            }

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                orientation: Qt.Vertical
                onWheel: (e) => tiles.scrollBy(e.angleDelta.y !== 0 ? e.angleDelta.y : e.angleDelta.x)
            }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                orientation: Qt.Horizontal
                onWheel: (e) => { if (e.angleDelta.y === 0) tiles.scrollBy(e.angleDelta.x) }
            }
            function scrollBy(d) {
                tiles.contentX = Math.max(0, Math.min(Math.max(0, tiles.contentWidth - tiles.width), tiles.contentX - d))
            }
        }
    }

    // ── Jobs ─────────────────────────────────────────────────────
    Card {
        id: jobs
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.preferredWidth: 282

        readonly property var list: JobsState.shown
        readonly property bool anyDone: JobsState.running.length < jobs.list.length

        IText {
            id: jobsTitle
            x: 16
            y: 13
            text: I18n.tr("Travaux")
            font.weight: Font.DemiBold
        }
        PillButton {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: jobsTitle.verticalCenter
            visible: jobs.anyDone
            text: I18n.tr("Vider")
            fontSize: 11
            h: 24
            padX: 11
            onClicked: JobsState.clearFinished()
        }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 8
            width: parent.width - 32
            spacing: 4
            visible: jobs.list.length === 0
            IText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: I18n.tr("Rien en cours")
                color: "#D1D1D6"
                font.weight: Font.Medium
            }
            IText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: I18n.tr("Mises à jour, téléchargements, timelapses et rendus s'affichent ici.")
                color: root.gray
                font.pixelSize: 11
                wrapMode: Text.Wrap
                maximumLineCount: 2
            }
        }

        ListView {
            x: 8
            y: 42
            width: parent.width - 16
            height: parent.height - y - 8
            clip: true
            model: jobs.list.map(function(j) { return j.id })
            boundsBehavior: Flickable.StopAtBounds

            // By id, so a row survives the updates that arrive every second.
            delegate: Item {
                id: row
                required property string modelData
                readonly property var j: {
                    for (var i = 0; i < jobs.list.length; i++) if (jobs.list[i].id === row.modelData) return jobs.list[i]
                    return null
                }
                readonly property string state_: row.j ? row.j.state : ""
                readonly property bool over: row.state_ === "done" || row.state_ === "failed"
                readonly property color tint: row.state_ === "failed" ? root.red : row.state_ === "waiting" ? root.orange
                                            : row.state_ === "done" ? root.green : root.blue
                readonly property bool hot: rowHover.hovered

                width: ListView.view.width
                height: 42
                visible: row.j !== null

                HoverHandler { id: rowHover }
                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: Qt.rgba(1, 1, 1, row.hot ? 0.07 : 0)
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: row.j !== null && JobsState.canOpen(row.j)
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { JobsState.open(row.j); NotchState.close() }
                }

                ProgressRing {
                    id: ring
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 28
                    height: 28
                    thickness: 3
                    color: row.tint
                    value: row.over ? 1 : row.j && typeof row.j.progress === "number" ? row.j.progress : 0
                    Behavior on value { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                    Glyph {
                        anchors.centerIn: parent
                        icon: !row.j ? "" : row.state_ === "done" ? "notch/check.svg" : row.state_ === "failed" ? "notch/x.svg" : JobsState.icon(row.j)
                        size: 12
                        tint: row.over || row.state_ === "waiting" ? row.tint : "#E5E5EA"
                    }
                }
                Column {
                    x: ring.x + ring.width + 10
                    width: parent.width - x - side.width - 12
                    anchors.verticalCenter: parent.verticalCenter
                    IText {
                        width: parent.width
                        text: row.j ? JobsState.title(row.j) : ""
                        elide: Text.ElideMiddle
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                    IText {
                        width: parent.width
                        text: row.j ? JobsState.detail(row.j) : ""
                        color: row.state_ === "waiting" ? root.orange : root.gray
                        font.pixelSize: 11
                    }
                }
                Row {
                    id: side
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    IText {
                        visible: !row.over && row.j !== null && typeof row.j.progress === "number"
                        rounded: true
                        text: visible ? Math.round(row.j.progress * 100) + "%" : ""
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                    IconButton {
                        visible: row.hot && row.state_ === "done" && row.j.path !== ""
                        icon: "notch/inbox.svg"
                        size: 24
                        iconSize: 12
                        onClicked: ShelfState.add([row.j.path])
                    }
                    IconButton {
                        visible: row.hot && row.over
                        icon: "notch/x.svg"
                        size: 24
                        iconSize: 12
                        onClicked: JobsState.dismiss(row.modelData)
                    }
                }
            }
        }
    }
}
