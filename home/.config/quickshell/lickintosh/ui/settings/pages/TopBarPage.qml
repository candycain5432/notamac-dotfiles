import QtQuick
import QtQuick.Layouts
import qs.services
import qs.ui.settings.widgets

ContentPage {
    id: root

    ContentSection {
        title: I18n.tr("Notch")

        ConfigSwitch {
            text: I18n.tr("Afficher la notch")
            checked: ShellConfig.options.topbar.notchVisible
            onToggled: function(v) { ShellConfig.options.topbar.notchVisible = v }
        }

        ConfigSwitch {
            text: I18n.tr("Coller au bord de l'écran")
            enabled: ShellConfig.options.topbar.notchVisible
            checked: ShellConfig.options.topbar.notchStyle !== "island"
            onToggled: function(v) { ShellConfig.options.topbar.notchStyle = v ? "notch" : "island" }
        }

        ConfigSwitch {
            text: I18n.tr("Masquer quand rien ne se passe")
            enabled: ShellConfig.options.topbar.notchVisible
            checked: ShellConfig.options.topbar.notchHideIdle
            onToggled: function(v) { ShellConfig.options.topbar.notchHideIdle = v }
        }

        ConfigSwitch {
            text: I18n.tr("Paroles en direct")
            enabled: ShellConfig.options.topbar.notchVisible
            checked: ShellConfig.options.topbar.notchLyrics
            onToggled: function(v) { ShellConfig.options.topbar.notchLyrics = v }
        }

        ConfigSwitch {
            text: I18n.tr("Notifications dans la notch")
            enabled: ShellConfig.options.topbar.notchVisible
            checked: ShellConfig.options.topbar.notchNotifications
            onToggled: function(v) { ShellConfig.options.topbar.notchNotifications = v }
        }
    }

    ContentSection {
        title: I18n.tr("Horloge")

        ConfigSwitch {
            text: I18n.tr("Afficher l'horloge")
            checked: ShellConfig.options.topbar.clockVisible
            onToggled: function(v) { ShellConfig.options.topbar.clockVisible = v }
        }

        ConfigSwitch {
            text: I18n.tr("Afficher la date")
            enabled: ShellConfig.options.topbar.clockVisible
            checked: ShellConfig.options.topbar.clockTextVisible
            onToggled: function(v) { ShellConfig.options.topbar.clockTextVisible = v }
        }

        ConfigSwitch {
            text: I18n.tr("Afficher le badge de notification")
            enabled: ShellConfig.options.topbar.clockVisible
            checked: ShellConfig.options.topbar.clockBadgeVisible
            onToggled: function(v) { ShellConfig.options.topbar.clockBadgeVisible = v }
        }
    }

    ContentSection {
        title: I18n.tr("Batterie")

        ConfigSwitch {
            text: I18n.tr("Afficher la batterie")
            checked: ShellConfig.options.topbar.batteryVisible
            onToggled: function(v) { ShellConfig.options.topbar.batteryVisible = v }
        }

        ConfigSwitch {
            text: I18n.tr("Afficher le texte")
            enabled: ShellConfig.options.topbar.batteryVisible
            checked: ShellConfig.options.topbar.batteryTextVisible
            onToggled: function(v) { ShellConfig.options.topbar.batteryTextVisible = v }
        }

        ConfigSwitch {
            text: I18n.tr("Afficher l'icône")
            enabled: ShellConfig.options.topbar.batteryVisible
            checked: ShellConfig.options.topbar.batteryIconVisible
            onToggled: function(v) { ShellConfig.options.topbar.batteryIconVisible = v }
        }
    }

    ContentSection {
        title: I18n.tr("Éléments affichés")

        ConfigSwitch {
            text: I18n.tr("Bluetooth")
            checked: ShellConfig.options.topbar.showBluetooth
            onToggled: function(v) { ShellConfig.options.topbar.showBluetooth = v }
        }

        ConfigSwitch {
            text: I18n.tr("Wi-Fi")
            checked: ShellConfig.options.topbar.showWifi
            onToggled: function(v) { ShellConfig.options.topbar.showWifi = v }
        }

        ConfigSwitch {
            text: "Memory"
            checked: ShellConfig.options.topbar.showMemory
            onToggled: function(v) { ShellConfig.options.topbar.showMemory = v }
        }

        ConfigSwitch {
            text: "Memory: only when it's getting full"
            enabled: ShellConfig.options.topbar.showMemory
            checked: ShellConfig.options.topbar.memoryOnlyWhenLow
            onToggled: function(v) { ShellConfig.options.topbar.memoryOnlyWhenLow = v }
        }

        ConfigSwitch {
            text: I18n.tr("Icônes système (tray)")
            checked: ShellConfig.options.topbar.showSystemTray
            onToggled: function(v) { ShellConfig.options.topbar.showSystemTray = v }
        }

        ConfigSwitch {
            text: I18n.tr("Control Center")
            checked: ShellConfig.options.topbar.showControlCenter
            onToggled: function(v) { ShellConfig.options.topbar.showControlCenter = v }
        }

        ConfigSwitch {
            text: I18n.tr("IA")
            checked: ShellConfig.options.topbar.showAI
            onToggled: function(v) { ShellConfig.options.topbar.showAI = v }
        }

        ConfigSwitch {
            text: I18n.tr("Spotlight")
            checked: ShellConfig.options.topbar.showSpotlight
            onToggled: function(v) { ShellConfig.options.topbar.showSpotlight = v }
        }
    }

    ContentSection {
        title: I18n.tr("Comportement")

        ConfigSwitch {
            text: I18n.tr("Masquer et afficher automatiquement la barre")
            checked: ShellConfig.options.menuBar.autoHide
            onToggled: function(v) { ShellConfig.options.menuBar.autoHide = v }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: 20
    }
}
