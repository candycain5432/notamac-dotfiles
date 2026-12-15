pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.services
import qs.components
import qs.ui.settings.widgets

ContentPage {
    id: root

    readonly property int rowHeight: 44
    readonly property int iconSize:  20

    property string _passwordForSSID:   ""
    property string _connectingSSID:    ""
    property string _disconnectingSSID: ""
    property var    _failedSSIDs:       ({})

    readonly property var _knownNetworks: NetworkManager.networksKnown.filter(function(n) { return !n.active })
    readonly property var _otherNetworks: NetworkManager.networks.filter(function(n) {
        return !n.active && NetworkManager.networksKnown.indexOf(n) === -1
    })

    Timer {
        interval: 4000
        running:  true
        repeat:   true
        onTriggered: {
            var interacting = root._passwordForSSID !== "" || root._ctxNet !== null || root._detailsOpen
            if (!NetworkManager.busy && !interacting) NetworkManager.refresh()
        }
    }

    Connections {
        target: NetworkManager
        function onActiveChanged() {
            if (NetworkManager.active !== null) {
                root._disconnectingSSID = ""
                if (NetworkManager.active.ssid) {
                    delete root._failedSSIDs[NetworkManager.active.ssid]
                    root._failedSSIDsChanged()
                }
                root._passwordForSSID = ""
            }
        }
        function onConnectionFailed(ssid, reason, message) {
            root._passwordForSSID = ""
        }
        function onPasswordRequired(ssid) {
            root._failedSSIDs[ssid] = true
            root._failedSSIDsChanged()
            root._passwordForSSID = ssid
        }
        function onBusyChanged() {
            if (!NetworkManager.busy) root._connectingSSID = ""
        }
    }

    ContentSection {
        title: ""

        ConfigSwitch {
            text: I18n.tr("Wi-Fi")
            description: I18n.tr("Configurer le Wi-Fi pour connecter cet appareil à internet.")
            checked: NetworkManager.wifiEnabled
            onToggled: function(value) { NetworkManager.enableWifi(value) }
        }

        // The connected network. Clicking it opens its details; right-click to disconnect or forget.
        Item {
            Layout.fillWidth: true
            Layout.topMargin: 6
            implicitHeight: _activeRow.implicitHeight
            visible: NetworkManager.wifiEnabled

            RowLayout {
                id: _activeRow
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    radius: 15
                    color: NetworkManager.active ? Theme.accent : Theme.fillControl

                    CFVI {
                        anchors.centerIn: parent
                        icon: root._signalIcon(NetworkManager.active)
                        size: root.iconSize
                        color: NetworkManager.active ? Theme.onAccent : Theme.textSecondary
                    }
                }

                Column {
                    Layout.fillWidth: true
                    spacing: 1

                    CFText {
                        text: NetworkManager.active ? NetworkManager.active.ssid
                              : (NetworkManager.wifiEnabled ? I18n.tr("Non connecté") : I18n.tr("Wi-Fi désactivé"))
                        font.pixelSize: 14
                        color: Theme.textPrimary
                    }

                    CFText {
                        text: I18n.tr("Connecté")
                        font.pixelSize: 12
                        color: Theme.success
                        visible: NetworkManager.active !== null
                    }
                }

                CFVI {
                    icon: "lock.svg"
                    size: 13
                    gray: true
                    visible: NetworkManager.active !== null && NetworkManager.active.isSecure
                }

                Rectangle {
                    id: _detailsBtn
                    visible: NetworkManager.active !== null
                    Layout.preferredWidth: 70
                    Layout.preferredHeight: 28
                    radius: 8
                    color: _detailsBtnMouse.containsMouse ? Theme.fillControlHover : Theme.fillControl
                    border.color: Theme.controlRim
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 100 } }

                    CFText {
                        anchors.centerIn: parent
                        text: I18n.tr("Détails…")
                        font.pixelSize: 12
                        color: Theme.textPrimary
                    }

                    MouseArea {
                        id: _detailsBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (NetworkManager.active) root.openDetails(NetworkManager.active.ssid)
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                anchors.rightMargin: _detailsBtn.visible ? _detailsBtn.width + 10 : 0
                enabled: NetworkManager.active !== null
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: function(mouse) {
                    if (!NetworkManager.active) return
                    if (mouse.button === Qt.RightButton) {
                        var pos = mapToItem(root, mouse.x, mouse.y)
                        root.openContextMenu(NetworkManager.active, pos.x, pos.y)
                    } else {
                        root.openDetails(NetworkManager.active.ssid)
                    }
                }
            }
        }
    }

    ContentSection {
        title: I18n.tr("Réseaux connus")
        visible: NetworkManager.wifiEnabled && root._knownNetworks.length > 0
        contentSpacing: 0

        Repeater {
            model: root._knownNetworks
            delegate: NetRow {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                net: modelData
                isActive: false
                showSeparator: index > 0
            }
        }
    }

    ContentSection {
        title: I18n.tr("Autres réseaux")
        visible: NetworkManager.wifiEnabled
        contentSpacing: 0

        Repeater {
            id: _otherNets
            model: root._otherNetworks
            delegate: NetRow {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                net: modelData
                isActive: false
                showSeparator: index > 0
            }
        }

        // Nothing in range, or the Wi-Fi chip froze: "Restart Wi-Fi" below is the cure for that.
        CFText {
            visible: _otherNets.count === 0
            Layout.fillWidth: true
            Layout.preferredHeight: root.rowHeight
            verticalAlignment: Text.AlignVCenter
            leftPadding: 4
            text: NetworkManager.networksListed ? I18n.tr("Aucun réseau trouvé") : I18n.tr("Recherche de réseaux…")
            font.pixelSize: 13
            gray: true
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 8

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredWidth: 76
                Layout.preferredHeight: 28
                radius: 8
                color: _otherBtnMouse.containsMouse ? Theme.fillControlHover : Theme.fillControl
                border.color: Theme.controlRim
                border.width: 1
                Behavior on color { ColorAnimation { duration: 100 } }

                CFText {
                    anchors.centerIn: parent
                    text: I18n.tr("Autre…")
                    font.pixelSize: 12
                    color: Theme.textPrimary
                }

                MouseArea {
                    id: _otherBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openManualJoin()
                }
            }
        }
    }

    ContentSection {
        title: ""

        // Reloads the Wi-Fi driver through wifi-reset.service (see NetworkManager.restartWifi).
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Column {
                Layout.fillWidth: true
                spacing: 2

                CFText {
                    text: I18n.tr("Redémarrer le Wi-Fi")
                    font.pixelSize: 14
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                    width: parent.width
                }

                CFText {
                    text: NetworkManager.wifiRestartFailed ? I18n.tr("Impossible de redémarrer le Wi-Fi")
                        : I18n.tr("Si le Wi-Fi ne trouve plus aucun réseau, cela relance la puce Wi-Fi. La connexion est coupée quelques secondes.")
                    font.pixelSize: 12
                    color: NetworkManager.wifiRestartFailed ? Theme.danger : Theme.textSecondary
                    wrapMode: Text.WordWrap
                    width: parent.width
                }
            }

            Rectangle {
                Layout.preferredWidth: Math.max(90, _restartLabel.implicitWidth + 24)
                Layout.preferredHeight: 28
                radius: 8
                color: _restartMouse.containsMouse && _restartMouse.enabled ? Theme.fillControlHover : Theme.fillControl
                border.color: Theme.controlRim
                border.width: 1
                opacity: NetworkManager.wifiRestarting ? 0.6 : 1
                Behavior on color { ColorAnimation { duration: 100 } }

                CFText {
                    id: _restartLabel
                    anchors.centerIn: parent
                    text: NetworkManager.wifiRestarting ? I18n.tr("Redémarrage…") : I18n.tr("Redémarrer")
                    font.pixelSize: 12
                    color: Theme.textPrimary
                }

                MouseArea {
                    id: _restartMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !NetworkManager.wifiRestarting
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: NetworkManager.restartWifi()
                }
            }
        }
    }

    function _signalIcon(net) {
        var s = net ? (net.strength || 0) : 0
        if (s >= 80) return "wifi/nm-signal-100-symbolic.svg"
        if (s >= 55) return "wifi/nm-signal-66-symbolic.svg"
        if (s >= 25) return "wifi/nm-signal-33-symbolic.svg"
        return "wifi/nm-signal-0-symbolic.svg"
    }

    property var  _ctxNet: null
    property real _ctxX: 0
    property real _ctxY: 0

    function openContextMenu(net, x, y) {
        root._ctxNet = net
        root._ctxX = x
        root._ctxY = y
    }

    function closeContextMenu() {
        root._ctxNet = null
    }

    property bool _detailsOpen: false

    function openDetails(ssid) {
        root._detailsOpen = true
        NetworkManager.fetchConnectionDetails(ssid)
    }

    function closeDetails() {
        root._detailsOpen = false
        NetworkManager.clearConnectionDetails()
    }

    property bool   _manualJoinOpen: false
    property string _manualSSID:     ""
    property string _manualPassword: ""
    property bool   _manualSecure:   true
    property bool   _manualError:    false

    function openManualJoin() {
        root._manualSSID     = ""
        root._manualPassword = ""
        root._manualSecure   = true
        root._manualError    = false
        root._manualJoinOpen = true
    }

    function closeManualJoin() {
        root._manualJoinOpen = false
    }

    function submitManualJoin() {
        if (root._manualSSID.trim().length === 0) {
            root._manualError = true
            return
        }
        root._connectingSSID = root._manualSSID
        NetworkManager.connectToNetwork(root._manualSSID, root._manualSecure ? root._manualPassword : "")
        root.closeManualJoin()
    }

    component NetRow: Item {
        id: _nr
        property var  net:      null
        property bool isActive: false
        property bool showSeparator: false
        property bool _hovered: false

        readonly property string signalIcon: root._signalIcon(_nr.net)

        readonly property bool _showPassword: !isActive
                                              && net !== null
                                              && net.isSecure
                                              && root._passwordForSSID === net.ssid

        readonly property string _failMsg: _nr.net ? NetworkManager.failureMessage(_nr.net.ssid) : ""
        readonly property bool _showFailure: !isActive && !_showPassword && _failMsg !== ""

        readonly property bool _showError: _nr.net
                                           && root._failedSSIDs[_nr.net.ssid] === true
                                           && _nr._showPassword

        Layout.preferredHeight: _showPassword ? root.rowHeight + _pwArea.height
                                              : _showFailure ? root.rowHeight + _failText.implicitHeight + 10 : root.rowHeight

        Rectangle {
            anchors.fill:    parent
            anchors.margins: 3
            radius:          8
            color:           _nr._hovered && !_nr._showPassword ? Theme.fillHover : "transparent"
        }

        Rectangle {
            visible: _nr.showSeparator
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 44
            height: 1
            color: Theme.separator
        }

        RowLayout {
            id: _row
            anchors.left:  parent.left
            anchors.right: parent.right
            anchors.top:   parent.top
            height: root.rowHeight
            spacing: 14

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 15
                color: _nr.isActive ? Theme.accent : Theme.fillControl

                CFVI {
                    anchors.centerIn: parent
                    icon: _nr.signalIcon
                    size: root.iconSize
                    color: _nr.isActive ? Theme.onAccent : Theme.textPrimary
                }
            }

            CFText {
                text: _nr.net ? _nr.net.ssid : ""
                font.pixelSize: 14
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            CFText {
                text: I18n.tr("Déconnexion…")
                font.pixelSize: 12
                gray: true
                visible: _nr.isActive && _nr.net && root._disconnectingSSID === _nr.net.ssid
            }

            CFText {
                text: I18n.tr("Connexion…")
                font.pixelSize: 12
                gray: true
                visible: !_nr.isActive && _nr.net && root._connectingSSID === _nr.net.ssid
            }

            CFVI {
                icon: "lock.svg"
                size: 13
                visible: _nr.net && _nr.net.isSecure
                gray: true
            }
        }

        CFText {
            id: _failText
            visible: _nr._showFailure
            anchors.top: _row.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 44
            anchors.rightMargin: 12
            text: _nr._failMsg
            color: Theme.danger
            font.pixelSize: 11
            wrapMode: Text.WordWrap
        }

        Item {
            id: _pwArea
            anchors.top:   _row.bottom
            anchors.left:  parent.left
            anchors.right: parent.right
            height: (_nr._showError ? _errorText.implicitHeight + _errorText.bottomPadding : 0) + _pwField.height + 8
            visible: _nr._showPassword
            opacity: _nr._showPassword ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 160 } }

            CFText {
                id: _errorText
                visible: _nr._showError
                text: NetworkManager.failureMessage(_nr.net ? _nr.net.ssid : "") || I18n.tr("Mot de passe incorrect, réessayez")
                color: Theme.danger
                font.pixelSize: 11
                anchors.top:  parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                wrapMode: Text.WordWrap
                bottomPadding: 6
            }

            TextField {
                id: _pwField
                anchors.top: _nr._showError ? _errorText.bottom : parent.top
                anchors.left: parent.left
                anchors.right: _joinBtn.left
                anchors.rightMargin: 8
                height: 32
                echoMode: TextInput.Password
                placeholderText: I18n.tr("Mot de passe")
                color: Theme.textPrimary
                font.pixelSize: 13
                renderType: Text.NativeRendering
                selectionColor: Theme.accent
                selectedTextColor: Theme.onAccent
                placeholderTextColor: Theme.textTertiary
                background: Rectangle {
                    radius: 8
                    color: Theme.fillControl
                    border.color: _nr._showError ? Theme.danger : Theme.controlRim
                    border.width: 1
                }
                onAccepted: {
                    if (_nr.net) {
                        root._connectingSSID  = _nr.net.ssid
                        root._passwordForSSID = ""
                        NetworkManager.connectToNetwork(_nr.net.ssid, text)
                        text = ""
                    }
                }
                onVisibleChanged: {
                    if (visible) forceActiveFocus()
                }
            }

            Rectangle {
                id: _joinBtn
                anchors.top: _pwField.top
                anchors.right: parent.right
                width: 72
                height: 32
                radius: 8
                color: _joinBtnMouse.containsMouse ? Qt.lighter(Theme.accent, 1.15) : Theme.accent
                Behavior on color { ColorAnimation { duration: 100 } }

                CFText {
                    anchors.centerIn: parent
                    text: I18n.tr("Joindre")
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.onAccent
                }

                MouseArea {
                    id: _joinBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (_nr.net) {
                            root._connectingSSID  = _nr.net.ssid
                            root._passwordForSSID = ""
                            NetworkManager.connectToNetwork(_nr.net.ssid, _pwField.text)
                            _pwField.text = ""
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.left:   parent.left
            anchors.right:  parent.right
            anchors.top:    parent.top
            anchors.bottom: _row.bottom
            z: 10
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onEntered: _nr._hovered = true
            onExited:  _nr._hovered = false
            onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    if (!_nr.net) return
                    var pos = _nr.mapToItem(root, mouse.x, mouse.y)
                    root.openContextMenu(_nr.net, pos.x, pos.y)
                    return
                }
                if (_nr.isActive) {
                    if (_nr.net) root._disconnectingSSID = _nr.net.ssid
                    NetworkManager.disconnectFromNetwork()
                    return
                }
                var isKnown  = NetworkManager.networksKnown.indexOf(_nr.net) !== -1
                var isFailed = _nr.net && root._failedSSIDs[_nr.net.ssid] === true
                if (_nr.net && (_nr.net.isSecure && !isKnown || isFailed)) {
                    root._passwordForSSID = (root._passwordForSSID === _nr.net.ssid)
                                             ? "" : _nr.net.ssid
                } else if (_nr.net) {
                    root._connectingSSID = _nr.net.ssid
                    NetworkManager.connectToNetwork(_nr.net.ssid, "")
                }
            }
        }
    }

    component CtxItem: Rectangle {
        id: _ci
        property string label: ""
        property bool destructive: false
        signal activated()
        width: parent.width
        height: 32
        radius: 6
        property bool _hov: false
        color: _ci._hov ? Theme.fillHover : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }

        CFText {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: _ci.label
            font.pixelSize: 13
            font.weight: Font.Bold
            color: _ci.destructive ? Theme.danger : Theme.textPrimary
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: _ci._hov = true
            onExited:  _ci._hov = false
            onClicked: {
                _ci.activated()
                root.closeContextMenu()
            }
        }
    }

    Loader {
        parent: root
        anchors.fill: parent
        active: root._ctxNet !== null
        z: 1000

        sourceComponent: Rectangle {
            anchors.fill: parent
            color: "transparent"

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.closeContextMenu()
                onWheel: function(wheel) { wheel.accepted = true }
            }

            Rectangle {
                id: _wifiCtxMenu
                x: Math.min(root._ctxX, root.width - width - 8)
                y: root._ctxY
                width: 170
                radius: 10
                color: Theme.popup("#e6202020")
                border.color: Theme.controlRim
                border.width: 1
                implicitHeight: _wifiCtxCol.implicitHeight + 8
                height: implicitHeight

                Column {
                    id: _wifiCtxCol
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: 4
                    spacing: 2

                    CtxItem {
                        label: root._ctxNet && root._ctxNet.active ? I18n.tr("Déconnecter") : I18n.tr("Connecter")
                        onActivated: {
                            if (!root._ctxNet) return
                            if (root._ctxNet.active) {
                                root._disconnectingSSID = root._ctxNet.ssid
                                NetworkManager.disconnectFromNetwork()
                            } else {
                                root._connectingSSID = root._ctxNet.ssid
                                NetworkManager.connectToNetwork(root._ctxNet.ssid, "")
                            }
                        }
                    }

                    CtxItem {
                        visible: root._ctxNet && NetworkManager.networksKnown.indexOf(root._ctxNet) !== -1
                        height: visible ? 32 : 0
                        label: I18n.tr("Oublier ce réseau")
                        destructive: true
                        onActivated: {
                            if (root._ctxNet) {
                                NetworkManager.forgetNetwork(root._ctxNet.ssid)
                            }
                        }
                    }
                }
            }
        }
    }

    Loader {
        parent: root
        anchors.fill: parent
        active: root._detailsOpen
        z: 9999

        sourceComponent: Rectangle {
            anchors.fill: parent
            color: "transparent"

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.closeDetails()
                onWheel: function(wheel) { wheel.accepted = true }
            }

            Rectangle {
                id: _detailsCard
            width: Math.min(560, root.width - 32)
            height: _detailsCol.implicitHeight + 32
            anchors.centerIn: parent
            radius: 14
            color: Theme.popup("#e6202020")
            border.color: Theme.controlRim
            border.width: 1

            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            ColumnLayout {
                id: _detailsCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 20
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        color: Theme.accent

                        CFVI {
                            anchors.centerIn: parent
                            icon: root._signalIcon(NetworkManager.active && NetworkManager.active.ssid === NetworkManager.detailsSSID ? NetworkManager.active : null)
                            size: 16
                            color: Theme.onAccent
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 1

                        CFText {
                            text: NetworkManager.detailsSSID
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            color: Theme.textPrimary
                            elide: Text.ElideRight
                        }

                        CFText {
                            text: NetworkManager.active && NetworkManager.active.ssid === NetworkManager.detailsSSID ? I18n.tr("Connecté") : I18n.tr("Non connecté")
                            font.pixelSize: 12
                            color: NetworkManager.active && NetworkManager.active.ssid === NetworkManager.detailsSSID ? Theme.success : Theme.textSecondary
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: 11
                        color: _closeBtnMouse.containsMouse ? Theme.fillHover : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        CFVI {
                            anchors.centerIn: parent
                            icon: "x.svg"
                            size: 12
                            gray: true
                        }

                        MouseArea {
                            id: _closeBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeDetails()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.separator
                }

                CFText {
                    text: I18n.tr("Analyse en cours…")
                    font.pixelSize: 12
                    gray: true
                    visible: NetworkManager.detailsLoading
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: !NetworkManager.detailsLoading

                    component DetailRow: RowLayout {
                        property string label: ""
                        property string value: ""
                        Layout.fillWidth: true
                        visible: value.length > 0

                        CFText {
                            text: label
                            font.pixelSize: 12
                            gray: true
                            Layout.preferredWidth: 150
                        }

                        CFText {
                            text: value
                            font.pixelSize: 12
                            color: Theme.textPrimary
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }

                    component DetailDropdown: RowLayout {
                        id: _ddRoot
                        property string label: ""
                        property string value: ""
                        Layout.fillWidth: true

                        CFText {
                            text: _ddRoot.label
                            font.pixelSize: 12
                            gray: true
                            Layout.preferredWidth: 150
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: 6
                            color: Theme.fillControl
                            border.color: Theme.controlRim
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 4

                                CFText {
                                    text: _ddRoot.value
                                    font.pixelSize: 12
                                    color: Theme.textPrimary
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                CFVI {
                                    icon: "chevron-down.svg"
                                    size: 9
                                    gray: true
                                }
                            }
                        }
                    }

                    CFText {
                        text: I18n.tr("Configuration IPv4")
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        gray: true
                        Layout.topMargin: 4
                    }

                    DetailDropdown { label: I18n.tr("Configurer IPv4"); value: NetworkManager.detailsIPv4Method.length > 0 ? NetworkManager.detailsIPv4Method : I18n.tr("Utilisation du DHCP") }
                    DetailRow { label: I18n.tr("Adresse IP");              value: NetworkManager.detailsIPv4 }
                    DetailRow { label: I18n.tr("Masque de sous-réseau");   value: NetworkManager.detailsSubnet }
                    DetailRow { label: I18n.tr("Routeur");                 value: NetworkManager.detailsRouter }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            Layout.preferredHeight: 28
                            radius: 7
                            color: _renewBtnMouse.containsMouse ? Theme.fillControlHover : Theme.fillControl
                            border.color: Theme.controlRim
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 100 } }

                            CFText {
                                anchors.centerIn: parent
                                text: I18n.tr("Renouveler le bail DHCP")
                                font.pixelSize: 12
                                color: Theme.textPrimary
                            }

                            MouseArea {
                                id: _renewBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: NetworkManager.renewDhcpLease(NetworkManager.detailsSSID)
                            }
                        }
                    }

                    DetailRow { label: I18n.tr("ID client DHCP (si requis)"); value: "" }

                    CFText {
                        text: I18n.tr("Configuration IPv6")
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        gray: true
                        Layout.topMargin: 8
                    }

                    DetailDropdown { label: I18n.tr("Configurer IPv6"); value: NetworkManager.detailsIPv6Method.length > 0 ? NetworkManager.detailsIPv6Method : I18n.tr("Automatiquement") }
                    DetailRow { label: I18n.tr("Adresse IPv6"); value: NetworkManager.detailsIPv6 }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    height: 1
                    color: Theme.separator
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: _forgetLabel.implicitWidth + 24
                        Layout.preferredHeight: 28
                        radius: 7
                        color: _forgetBtnMouse.containsMouse ? "#14FF6B6B" : "transparent"
                        border.color: Theme.controlRim
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 100 } }

                        CFText {
                            id: _forgetLabel
                            anchors.centerIn: parent
                            text: I18n.tr("Oublier ce réseau…")
                            font.pixelSize: 12
                            color: Theme.danger
                        }

                        MouseArea {
                            id: _forgetBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                NetworkManager.forgetNetwork(NetworkManager.detailsSSID)
                                root.closeDetails()
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredWidth: 70
                        Layout.preferredHeight: 28
                        radius: 7
                        color: _cancelBtnMouse.containsMouse ? Theme.fillControlHover : Theme.fillControl
                        border.color: Theme.controlRim
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 100 } }

                        CFText {
                            anchors.centerIn: parent
                            text: I18n.tr("Annuler")
                            font.pixelSize: 12
                            color: Theme.textPrimary
                        }

                        MouseArea {
                            id: _cancelBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeDetails()
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 60
                        Layout.preferredHeight: 28
                        radius: 7
                        color: _okBtnMouse.containsMouse ? Qt.lighter(Theme.accent, 1.15) : Theme.accent
                        Behavior on color { ColorAnimation { duration: 100 } }

                        CFText {
                            anchors.centerIn: parent
                            text: I18n.tr("OK")
                            font.pixelSize: 12
                            color: Theme.onAccent
                        }

                        MouseArea {
                            id: _okBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeDetails()
                        }
                    }
                }
            }
        }
        }
    }

    Loader {
        parent: root
        anchors.fill: parent
        active: root._manualJoinOpen
        z: 9999

        sourceComponent: Rectangle {
            anchors.fill: parent
            color: "transparent"

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.closeManualJoin()
                onWheel: function(wheel) { wheel.accepted = true }
            }

            Rectangle {
                id: _manualCard
                width: Math.min(380, root.width - 32)
                height: _manualCol.implicitHeight + 32
                anchors.centerIn: parent
                radius: 14
                color: Theme.popup("#e6202020")
                border.color: Theme.controlRim
                border.width: 1

                MouseArea {
                    anchors.fill: parent
                    onClicked: {}
                }

                ColumnLayout {
                    id: _manualCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 20
                    spacing: 14

                    CFText {
                        text: I18n.tr("Autre réseau")
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Theme.textPrimary
                    }

                    CFText {
                        text: I18n.tr("Saisissez le nom d'un réseau Wi-Fi non diffusé.")
                        font.pixelSize: 12
                        gray: true
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 4

                        CFText {
                            text: I18n.tr("Nom du réseau")
                            font.pixelSize: 11
                            gray: true
                        }

                        TextField {
                            id: _ssidField
                            width: parent.width
                            height: 32
                            text: root._manualSSID
                            onTextChanged: {
                                root._manualSSID = text
                                if (text.trim().length > 0) root._manualError = false
                            }
                            placeholderText: I18n.tr("Nom du réseau")
                            color: Theme.textPrimary
                            font.pixelSize: 13
                            renderType: Text.NativeRendering
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.onAccent
                            placeholderTextColor: Theme.textTertiary
                            background: Rectangle {
                                radius: 8
                                color: Theme.fillControl
                                border.color: root._manualError ? Theme.danger : Theme.controlRim
                                border.width: 1
                            }
                        }

                        CFText {
                            text: I18n.tr("Un nom de réseau est requis")
                            font.pixelSize: 11
                            color: Theme.danger
                            visible: root._manualError
                        }
                    }

                    ConfigSwitch {
                        text: I18n.tr("Réseau sécurisé")
                        checked: root._manualSecure
                        onToggled: function(v) { root._manualSecure = v }
                    }

                    Column {
                        Layout.fillWidth: true
                        spacing: 4
                        visible: root._manualSecure

                        CFText {
                            text: I18n.tr("Mot de passe")
                            font.pixelSize: 11
                            gray: true
                        }

                        TextField {
                            id: _manualPwField
                            width: parent.width
                            height: 32
                            text: root._manualPassword
                            onTextChanged: root._manualPassword = text
                            echoMode: TextInput.Password
                            placeholderText: I18n.tr("Mot de passe")
                            color: Theme.textPrimary
                            font.pixelSize: 13
                            renderType: Text.NativeRendering
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.onAccent
                            placeholderTextColor: Theme.textTertiary
                            background: Rectangle {
                                radius: 8
                                color: Theme.fillControl
                                border.color: Theme.controlRim
                                border.width: 1
                            }
                            Keys.onReturnPressed: root.submitManualJoin()
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 8

                        Item { Layout.fillWidth: true }

                        Rectangle {
                            Layout.preferredWidth: 70
                            Layout.preferredHeight: 28
                            radius: 7
                            color: _manualCancelMouse.containsMouse ? Theme.fillControlHover : Theme.fillControl
                            border.color: Theme.controlRim
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 100 } }

                            CFText {
                                anchors.centerIn: parent
                                text: I18n.tr("Annuler")
                                font.pixelSize: 12
                                color: Theme.textPrimary
                            }

                            MouseArea {
                                id: _manualCancelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.closeManualJoin()
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 70
                            Layout.preferredHeight: 28
                            radius: 7
                            color: _manualJoinMouse.containsMouse ? Qt.lighter(Theme.accent, 1.15) : Theme.accent
                            Behavior on color { ColorAnimation { duration: 100 } }

                            CFText {
                                anchors.centerIn: parent
                                text: I18n.tr("Joindre")
                                font.pixelSize: 12
                                color: Theme.onAccent
                            }

                            MouseArea {
                                id: _manualJoinMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.submitManualJoin()
                            }
                        }
                    }
                }
            }
        }
    }
}
