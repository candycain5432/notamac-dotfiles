import QtQuick
import QtQuick.Layouts
import QtQuick.VectorImage
import QtQuick.Effects
import Quickshell.Services.Notifications
import Quickshell
import qs.services
import qs.ui.topbar.menubar
import qs.ui.topbar.notch
import qs.ui.topbar.statusarea
import qs.ui.topbar.statusarea.notifcenter

Rectangle {
    id: root
    readonly property bool themed: false
    signal toggleCC()
    signal toggleAppleMenu()
    signal toggleSpotlight()
    signal toggleAI()
    signal toggleNotifCenter()
    signal toggleWifi(int xPos)
    signal toggleBluetooth(int xPos)
    signal toggleBattery(int xPos)
    signal toggleVolume(int xPos)
    signal toggleMemory(int xPos)

    property var hostWindow: null
    property var notifServer: null
    property bool appleMenuOpened:  false
    property bool spotlightOpened:  false
    property int  notifUnreadCount: 0

    readonly property alias notchExpandedPanel: notchPill

    readonly property color themeBackground: "transparent"
    readonly property int   themeHeight:     32
    readonly property int   themeMargin:     20

    implicitHeight: themeHeight
    color:          themeBackground

    anchors.top:   parent.top
    anchors.left:  parent.left
    anchors.right: parent.right


    // The bar's text is always white: a soft shade keeps it readable on bright wallpapers.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.55) }
            GradientStop { position: 0.7; color: Qt.rgba(0, 0, 0, 0.38) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    readonly property real notchZoneLeft:  root.themeMargin + menuBarItem.width
    readonly property real notchZoneRight: root.width - root.themeMargin - statusAreaItem.width

    readonly property bool notchEnabled: ShellConfig.options.topbar.notchVisible

    onNotchEnabledChanged: {
        if (!notchEnabled && NotchState.expanded) NotchState.toggleExpanded()
    }

    Binding {
        target: NotchState
        property: "topbarZoneWidth"
        value: root.notchZoneRight - root.notchZoneLeft
    }

    Connections {
        target: root.notifServer
        function onNotification(notification) {
            if (NotifService.dndEnabled || !root.notchEnabled) return
            NotchState.notifyIncoming(notification.appName, notification.summary, notification.appIcon)
        }
    }

    RowLayout {
        anchors.fill:        parent
        anchors.leftMargin:  root.themeMargin
        anchors.rightMargin: root.themeMargin

        opacity: NotchState.expanded ? 0 : 1
        enabled: !NotchState.expanded
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Item {
            id: menuBarItem
            Layout.alignment: Qt.AlignLeft | Qt.AlignVCenter
            Layout.maximumWidth: root.width * 0.42
            implicitWidth:  Math.min(menuBarContent.implicitWidth, Layout.maximumWidth)
            implicitHeight: menuBarContent.implicitHeight
            clip: true

            MenuBar {
                id: menuBarContent
                anchors.fill: parent
                appleActive: root.appleMenuOpened
                onAppleClicked: root.toggleAppleMenu()
            }
        }

        Item {
            Layout.fillWidth: true
        }

        Item {
            id: statusAreaItem
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            implicitWidth:  statusAreaContent.implicitWidth
            implicitHeight: statusAreaContent.implicitHeight

            StatusArea {
                id: statusAreaContent
                anchors.fill: parent
                hostWindow:        root.hostWindow
                notifUnreadCount:  root.notifUnreadCount
                barWidth:          root.width
                onToggleCC:        root.toggleCC()
                onToggleSpotlight: root.toggleSpotlight()
                onToggleAI:        root.toggleAI()
                onToggleNotifCenter: root.toggleNotifCenter()
                onToggleWifi:      (x) => root.toggleWifi(x)
                onToggleBluetooth: (x) => root.toggleBluetooth(x)
                onToggleBattery:    (x) => root.toggleBattery(x)
                onToggleVolume:    (x) => root.toggleVolume(x)
                onToggleMemory:    (x) => root.toggleMemory(x)
            }
        }
    }

    // Clicking the bar around the opened island closes it.
    MouseArea {
        anchors.fill: parent
        enabled: NotchState.expanded
        visible: enabled
        onClicked: NotchState.close()
    }

    // Dynamic Island (ui/topbar/notch/Island.qml)
    Island {
        id: notchPill
        visible: root.notchEnabled
        barHeight: root.themeHeight
        zoneLeft: root.notchZoneLeft
        zoneRight: root.notchZoneRight
        barWidth: root.width
        onOpenNotifications: root.toggleNotifCenter()
    }
}
