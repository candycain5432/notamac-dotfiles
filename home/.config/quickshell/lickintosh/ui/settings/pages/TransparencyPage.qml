import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.components
import qs.ui.settings.widgets

// Settings -> Transparency: how see-through kitty, Thunar, Zen and every other
// app window are. tools/transparency.py stores the values and applies them
// (kitty.conf + running kitty windows, gtk-3.0 and gtk-4.0 gtk.css, Hyprland rules).
ContentPage {
    id: root

    readonly property string tool: Quickshell.shellPath("tools/transparency.py")
    readonly property var defaults: ({ reduce: false, kitty: 0.70, thunar: 0.70, zenActive: 0.97, zenInactive: 0.92, othersActive: 1.0, othersInactive: 1.0 })

    property var tp: root.defaults
    property bool loaded: false
    property string error: ""
    property bool _again: false

    // Average of the focused values; moving "All apps" sets them all to one value.
    readonly property real master: (tp.kitty + tp.thunar + tp.zenActive + tp.othersActive) / 4

    function change(values) {
        var n = Object.assign({}, root.tp)
        for (var k in values) n[k] = values[k]
        root.tp = n
        _applyTimer.restart()
    }

    function setAll(v) {
        function below(active, inactive) { return Math.max(0.3, Math.min(1, v - (active - inactive))) }
        root.change({
            kitty: v, thunar: v,
            zenActive: v, zenInactive: below(root.tp.zenActive, root.tp.zenInactive),
            othersActive: v, othersInactive: below(root.tp.othersActive, root.tp.othersInactive)
        })
    }

    function _push() {
        if (_setProc.running) { root._again = true; return }
        _setProc.command = ["python3", root.tool, "set", JSON.stringify(root.tp)]
        _setProc.running = true
    }

    // Applied when the slider rests for a moment, not on every pixel: each Hyprland
    // change adds a rule that only goes away at the next config reload.
    Timer { id: _applyTimer; interval: 220; onTriggered: root._push() }

    // Leaving the page (or closing Settings) right after a change still saves it.
    Component.onDestruction: {
        if (_applyTimer.running || root._again)
            Quickshell.execDetached(["python3", root.tool, "set", JSON.stringify(root.tp)])
    }

    Process {
        running: true
        command: ["python3", root.tool, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.tp = Object.assign({}, root.defaults, JSON.parse(text))
                    root.loaded = true
                } catch (e) {
                    root.error = I18n.tr("Impossible de lire les réglages de transparence.")
                }
            }
        }
    }

    Process {
        id: _setProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var r = JSON.parse(text)
                    root.error = r.error ? r.error : ""
                } catch (e) {
                    root.error = text.trim()
                }
            }
        }
        onExited: {
            if (root._again) { root._again = false; root._push() }
        }
    }

    component PctSlider: ConfigSlider {
        id: ps
        property real source: 1
        signal committed(real v)
        from: 30
        to: 100
        decimals: 0
        valueSuffix: " %"
        enabled: root.loaded && !root.tp.reduce
        opacity: enabled ? 1 : 0.45
        Binding { target: ps; property: "value"; value: ps.source * 100 }
        onMoved: function(v) { ps.committed(Math.round(v) / 100) }
    }

    component AppHeader: RowLayout {
        id: ah
        property string iconName: ""
        property string iconSource: IconResolver.byName(ah.iconName)
        property string name: ""
        property string note: ""
        Layout.fillWidth: true
        spacing: 10

        Image {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            Layout.alignment: Qt.AlignTop
            sourceSize: Qt.size(60, 60)
            source: ah.iconSource !== "" ? ah.iconSource : IconResolver.generic()
            fillMode: Image.PreserveAspectFit
            smooth: true
        }

        Column {
            Layout.fillWidth: true
            spacing: 2

            CFText {
                text: ah.name
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }

            CFText {
                width: parent.width
                text: ah.note
                font.pixelSize: 12
                gray: true
                wrapMode: Text.WordWrap
                visible: ah.note.length > 0
            }
        }
    }

    ContentSection {
        title: I18n.tr("Toutes les apps")

        ConfigSwitch {
            id: _reduce
            text: I18n.tr("Réduire la transparence")
            description: I18n.tr("Rend toutes les apps opaques. Vos réglages ci-dessous sont conservés.")
            enabled: root.loaded
            Binding { target: _reduce; property: "checked"; value: root.tp.reduce }
            onToggled: function(v) { root.change({ reduce: v }) }
        }

        PctSlider {
            text: I18n.tr("Toutes les apps")
            source: root.master
            onCommitted: function(v) { root.setAll(v) }
        }

        CFText {
            Layout.fillWidth: true
            text: I18n.tr("Règle toutes les apps à la fois. Ajustez ensuite chaque app ci-dessous.")
            font.pixelSize: 12
            gray: true
            wrapMode: Text.WordWrap
        }
    }

    ContentSection {
        AppHeader {
            iconName: "kitty"
            name: "Kitty"
            note: I18n.tr("Fond seulement : le texte reste net.")
        }
        PctSlider {
            text: I18n.tr("Fond")
            source: root.tp.kitty
            onCommitted: function(v) { root.change({ kitty: v }) }
        }
    }

    ContentSection {
        AppHeader {
            iconName: "zen-browser"
            name: "Zen"
            note: I18n.tr("Toute la fenêtre, texte compris.")
        }
        PctSlider {
            text: I18n.tr("Fenêtre active")
            source: root.tp.zenActive
            onCommitted: function(v) { root.change({ zenActive: v }) }
        }
        PctSlider {
            text: I18n.tr("Fenêtre inactive")
            source: root.tp.zenInactive
            onCommitted: function(v) { root.change({ zenInactive: v }) }
        }
    }

    ContentSection {
        AppHeader {
            iconName: "org.xfce.thunar"
            name: I18n.tr("Thunar et Fichiers (Nautilus)")
            note: I18n.tr("Fond seulement : le texte reste net. Les fenêtres déjà ouvertes changent quand vous rouvrez l'app.")
        }
        PctSlider {
            text: I18n.tr("Fond")
            source: root.tp.thunar
            onCommitted: function(v) { root.change({ thunar: v }) }
        }
    }

    ContentSection {
        AppHeader {
            iconSource: IconResolver.generic()
            name: I18n.tr("Autres apps")
            note: I18n.tr("Toutes les autres fenêtres, texte compris. Les fenêtres en plein écran restent opaques.")
        }
        PctSlider {
            text: I18n.tr("Fenêtre active")
            source: root.tp.othersActive
            onCommitted: function(v) { root.change({ othersActive: v }) }
        }
        PctSlider {
            text: I18n.tr("Fenêtre inactive")
            source: root.tp.othersInactive
            onCommitted: function(v) { root.change({ othersInactive: v }) }
        }
    }

    CFText {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        text: I18n.tr("La barre, le Dock et les panneaux se règlent dans Apparence.")
        font.pixelSize: 12
        gray: true
        wrapMode: Text.WordWrap
    }

    CFText {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        visible: ShellConfig.options.appearance.blurWindows
        text: I18n.tr("« Appliquer le flou aux fenêtres » (Apparence) règle aussi l'opacité de toutes les fenêtres et peut remplacer ces réglages.")
        font.pixelSize: 12
        color: "#ff9f0a"
        wrapMode: Text.WordWrap
    }

    CFText {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        visible: root.error.length > 0
        text: root.error
        font.pixelSize: 12
        color: "#ff453a"
        wrapMode: Text.WordWrap
    }

    Rectangle {
        Layout.preferredWidth: Math.max(150, _resetLabel.implicitWidth + 24)
        Layout.preferredHeight: 32
        radius: 16
        color: Theme.accent
        opacity: root.loaded ? 1 : 0.45

        CFText {
            id: _resetLabel
            anchors.centerIn: parent
            text: I18n.tr("Rétablir les valeurs par défaut")
            font.pixelSize: 13
            color: Theme.onAccent
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.loaded
            cursorShape: Qt.PointingHandCursor
            onClicked: root.change(root.defaults)
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 20
    }
}
