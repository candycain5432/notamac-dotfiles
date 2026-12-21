import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.services
import qs.components
import qs.ui.settings.widgets

ContentPage {
    id: root

    // Desktop widgets (the dashboard in ui/desktop/dashboard). Saved in
    // ~/.config/lickintosh/dashboard.json through tools/dashboard-config.py, which
    // keeps the private calendar link there and never prints it.
    readonly property string dashTool: Quickshell.shellPath("tools/dashboard-config.py")
    readonly property var dashWidgets: [
        { id: "clock",   label: "Horloge et date" },
        { id: "workspaces", label: "Espaces de travail" },
        { id: "weather", label: "Météo" },
        { id: "tasks",   label: "À faire" },
        { id: "media",   label: "Lecture en cours et paroles" },
        { id: "agenda",  label: "Agenda" },
        { id: "system",  label: "Système" },
        { id: "updates", label: "Mises à jour" },
        { id: "github",  label: "GitHub" }
    ]
    property var dash: ({ enabled: true, widgets: {}, calendar: false })
    property bool dashLoaded: false
    property bool _dashAgain: false

    function setDash(enabled, id, on) {
        var w = Object.assign({}, root.dash.widgets)
        if (id) w[id] = on
        root.dash = { enabled: enabled, widgets: w, calendar: root.dash.calendar }
        if (_dashSet.running) { root._dashAgain = true; return }
        _dashSet.command = ["python3", root.dashTool, "set", JSON.stringify({ enabled: root.dash.enabled, widgets: root.dash.widgets })]
        _dashSet.running = true
    }

    Process {
        running: true
        command: ["python3", root.dashTool, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.dash = JSON.parse(text); root.dashLoaded = true } catch (e) {}
            }
        }
    }

    Process {
        id: _dashSet
        onExited: {
            if (root._dashAgain) { root._dashAgain = false; root.setDash(root.dash.enabled) }
        }
    }

    ContentSection {
        title: I18n.tr("Widgets du bureau")

        ConfigSwitch {
            id: _dashMain
            text: I18n.tr("Afficher les widgets sur le bureau")
            description: I18n.tr("Horloge, météo, agenda et plus, directement sur le fond d'écran.")
            enabled: root.dashLoaded
            Binding { target: _dashMain; property: "checked"; value: root.dash.enabled }
            onToggled: function(v) { root.setDash(v) }
        }

        Repeater {
            model: root.dashWidgets

            ConfigSwitch {
                id: _dashRow
                required property var modelData
                visible: root.dash.enabled
                enabled: root.dashLoaded
                text: I18n.tr(_dashRow.modelData.label)
                description: _dashRow.modelData.id === "agenda" && root.dashLoaded && !root.dash.calendar
                    ? I18n.tr("Aucun calendrier connecté.") : ""
                Binding { target: _dashRow; property: "checked"; value: root.dash.widgets[_dashRow.modelData.id] !== false }
                onToggled: function(v) { root.setDash(root.dash.enabled, _dashRow.modelData.id, v) }
            }
        }
    }

    ContentSection {
        title: I18n.tr("Dock")

        ConfigSwitch {
            text: I18n.tr("Masquer et afficher automatiquement le Dock")
            checked: ShellConfig.options.dockAppearance.hoverToReveal
            onToggled: function(v) { ShellConfig.options.dockAppearance.hoverToReveal = v }
        }

        ConfigSlider {
            text: I18n.tr("Taille")
            value: ShellConfig.options.dockAppearance.iconSize
            from: 32
            to: 84
            decimals: 0
            valueSuffix: " px"
            onMoved: function(v) { ShellConfig.options.dockAppearance.iconSize = Math.round(v) }
        }

        ConfigSlider {
            text: I18n.tr("Échelle du Dock")
            value: ShellConfig.options.dockAppearance.iconScale
            from: 0.8
            to: 1.6
            decimals: 2
            onMoved: function(v) { ShellConfig.options.dockAppearance.iconScale = v }
        }

        ConfigSlider {
            text: I18n.tr("Débordement des icônes")
            value: ShellConfig.options.dockAppearance.iconOverflow
            from: -4
            to: 14
            decimals: 0
            valueSuffix: " px"
            onMoved: function(v) { ShellConfig.options.dockAppearance.iconOverflow = Math.round(v) }
        }

        ConfigSwitch {
            text: I18n.tr("Teinter les icônes")
            checked: ShellConfig.options.dockAppearance.iconTint
            onToggled: function(v) { ShellConfig.options.dockAppearance.iconTint = v }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 10
            visible: ShellConfig.options.dockAppearance.iconTint

            Repeater {
                model: ["#0a84ff", "#bf5af2", "#ff375f", "#ff453a", "#ff9f0a", "#ffd60a", "#30d158", "#40c8e0", "#8e8e93", "#ffffff", "#1c1c1e"]

                delegate: Rectangle {
                    id: _swatch
                    required property string modelData
                    width: 26
                    height: 26
                    radius: 13
                    color: _swatch.modelData
                    border.width: ShellConfig.options.dockAppearance.iconTintColor === _swatch.modelData ? 3 : 1
                    border.color: ShellConfig.options.dockAppearance.iconTintColor === _swatch.modelData ? Theme.accent : Theme.controlRim

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellConfig.options.dockAppearance.iconTintColor = _swatch.modelData
                    }
                }
            }
        }

        ConfigSlider {
            text: I18n.tr("Intensité de la teinte")
            visible: ShellConfig.options.dockAppearance.iconTint
            value: ShellConfig.options.dockAppearance.iconTintStrength
            from: 0.2
            to: 1.0
            decimals: 2
            onMoved: function(v) { ShellConfig.options.dockAppearance.iconTintStrength = v }
        }

        ConfigSwitch {
            text: I18n.tr("Grossissement à l'approche du curseur")
            checked: ShellConfig.options.dockAppearance.magnificationEnabled
            onToggled: function(v) { ShellConfig.options.dockAppearance.magnificationEnabled = v }
        }

        ConfigSlider {
            text: I18n.tr("Niveau de grossissement")
            visible: ShellConfig.options.dockAppearance.magnificationEnabled
            value: ShellConfig.options.dockAppearance.magnification
            from: 1.0
            to: 2.0
            decimals: 2
            onMoved: function(v) { ShellConfig.options.dockAppearance.magnification = v }
        }

        ConfigSwitch {
            text: I18n.tr("Icônes monochromes")
            checked: ShellConfig.options.dockAppearance.monochromeIcons
            onToggled: function(v) { ShellConfig.options.dockAppearance.monochromeIcons = v }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 20
    }
}
