import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components
import qs.ui.topbar.notch.parts
import qs.ui.topbar.notch.cards

// The opened island: date, weather and battery on top; Now Playing, to-do
// and timers below, or one of the other pages (system, maintenance, sync,
// shelf and jobs). Esc closes it.
Item {
    id: root

    required property Item island

    focus: true
    Keys.onEscapePressed: NotchState.close()
    Component.onCompleted: root.forceActiveFocus()

    readonly property color gray: "#9A9AA0"

    // ── Header ───────────────────────────────────────────────────
    Item {
        id: header
        x: 22
        y: 12
        width: parent.width - 44
        height: 30

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            IText {
                anchors.verticalCenter: parent.verticalCenter
                display: true
                text: Qt.locale(I18n.lang).toString(new Date(), "dddd d MMMM")
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: WeatherState.available
                spacing: 5

                WeatherIconGlyph {
                    anchors.verticalCenter: parent.verticalCenter
                    kind: WeatherState.kind
                    size: 18
                }
                IText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: NotchState.temp(WeatherState.tempC) + "  " + I18n.tr(WeatherState.description)
                    color: root.gray
                    font.pixelSize: 13
                }
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: NotchState.hasBattery
                spacing: 5

                Glyph {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: NotchState.batteryCharging ? "notch/battery-charging.svg" : "notch/battery.svg"
                    tint: NotchState.batteryCharging ? "#32D74B" : NotchState.batteryPercent <= 20 ? "#FF6961" : root.gray
                    size: 14
                }
                IText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: NotchState.batteryPercent + "%" + (NotchState.batteryEta === "" ? ""
                          : "  ·  " + (NotchState.batteryCharging ? I18n.tr("Pleine dans %1") : I18n.tr("Encore %1"))
                                         .replace("%1", NotchState.batteryEta))
                    color: root.gray
                    font.pixelSize: 12
                }
            }

            // Page switch
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: tabs.implicitWidth + 4
                height: 28
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.08)

                Rectangle {
                    x: 2 + NotchState.page * 34
                    y: 2
                    width: 34
                    height: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.16)
                    Behavior on x { NumberAnimation { duration: ShellMotion.spatial(0.5); easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.spatialCurve } }
                }

                Row {
                    id: tabs
                    x: 2
                    anchors.verticalCenter: parent.verticalCenter

                    Repeater {
                        model: ["notch/grid.svg", "notch/bar-chart2.svg", "notch/package.svg", "notch/upload-cloud.svg", "notch/inbox.svg"]

                        delegate: Item {
                            required property string modelData
                            required property int index
                            width: 34
                            height: 24

                            Glyph {
                                anchors.centerIn: parent
                                icon: parent.modelData
                                size: 14
                                tint: NotchState.page === parent.index ? "#FFFFFF" : "#8E8E93"
                            }
                            // Something to look at. Maintenance: updates (blue) or a restart
                            // (orange). Sync: changes to get. Shelf: a job is running.
                            Rectangle {
                                readonly property int page: parent.index
                                visible: NotchState.page !== page
                                         && (page === 2 ? MaintenanceState.updateCount > 0 || MaintenanceState.rebootNeeded
                                           : page === 3 ? SyncState.attention
                                           : page === 4 ? JobsState.running.length > 0 : false)
                                x: 22
                                y: 4
                                width: 5
                                height: 5
                                radius: 2.5
                                color: (page === 2 && MaintenanceState.rebootNeeded)
                                       || (page === 3 && SyncState.toGet === 0)
                                       || (page === 4 && JobsState.lead !== null && JobsState.lead.state === "waiting") ? "#FF9F0A" : "#0A84FF"
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NotchState.page = parent.index
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Pages ────────────────────────────────────────────────────
    Item {
        id: pages
        x: 14
        y: header.y + header.height + 10
        width: parent.width - 28
        height: parent.height - y - 14

        RowLayout {
            anchors.fill: parent
            spacing: 10
            opacity: NotchState.page === 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(1.1) } }

            NowPlayingCard {
                island: root.island
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.preferredWidth: 350
            }

            TodoCard {
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.preferredWidth: 250
            }

            TimersCard {
                Layout.fillHeight: true
                Layout.preferredWidth: 196
            }
        }

        Loader {
            anchors.fill: parent
            opacity: NotchState.page === 1 ? 1 : 0
            visible: opacity > 0
            active: visible
            Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(1.1) } }
            sourceComponent: Component { SystemPage {} }
        }

        Loader {
            anchors.fill: parent
            opacity: NotchState.page === 2 ? 1 : 0
            visible: opacity > 0
            active: visible
            Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(1.1) } }
            sourceComponent: Component { MaintenancePage {} }
        }

        Loader {
            anchors.fill: parent
            opacity: NotchState.page === 3 ? 1 : 0
            visible: opacity > 0
            active: visible
            Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(1.1) } }
            sourceComponent: Component { SyncPage {} }
        }

        Loader {
            anchors.fill: parent
            opacity: NotchState.page === 4 ? 1 : 0
            visible: opacity > 0
            active: visible
            Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(1.1) } }
            sourceComponent: Component { ShelfPage {} }
        }
    }
}
