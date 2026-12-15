import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.ui.settings.widgets
import qs.ui.installer.widgets

ContentPage {
    id: root

    ContentSection {
        title: "Lickintosh"
        IRow { icon: "settings/energy.svg"; title: I18n.tr("Démarrer"); subtitle: I18n.tr("Lance le shell dans ta session Hyprland"); IButton { main: true; text: I18n.tr("Démarrer"); onClicked: InstallerState.startShell() } }
        IRow { icon: "settings/update.svg"; title: I18n.tr("Redémarrer"); subtitle: I18n.tr("Arrête le shell puis le relance"); IButton { text: I18n.tr("Redémarrer"); onClicked: InstallerState.restartShell() } }
        IRow { icon: "settings/osd.svg"; title: I18n.tr("Arrêter"); subtitle: I18n.tr("Quitte le shell en cours"); IButton { text: I18n.tr("Arrêter"); destructive: true; onClicked: InstallerState.stopShell() } }
        IRow { icon: "settings/lockscreen.svg"; title: I18n.tr("Écran de verrouillage"); subtitle: I18n.tr("Essayer l'écran de verrouillage"); IButton { text: I18n.tr("Verrouiller"); onClicked: InstallerState.lockScreen() } }
    }

    ContentSection {
        title: I18n.tr("Plugin Hyprland")
        IRow {
            icon: "settings/update.svg"; title: I18n.tr("Recompiler le plugin")
            subtitle: I18n.tr("Recompile le plugin du verre et son module QML avec ta version de Hyprland, puis le recharge et relance le shell. À faire après une mise à jour de Hyprland.")
            IButton { main: true; text: InstallerState.busy && InstallerState.runKind === "plugin" ? I18n.tr("Compilation…") : I18n.tr("Recompiler"); enabled: !InstallerState.busy; onClicked: InstallerState.rebuildPlugin() }
        }
    }

    BarProgress { running: InstallerState.busy && InstallerState.runKind === "plugin" }
    CFText { visible: InstallerState.notice !== "" && InstallerState.runKind === "plugin"; text: InstallerState.notice; font.pixelSize: 12; gray: true }
    LogView { visible: InstallerState.runKind === "plugin"; viewHeight: 240 }

    ContentSection {
        title: I18n.tr("Configuration")
        IRow { icon: "settings/general.svg"; title: I18n.tr("Dossier de configuration Hyprland"); IButton { text: I18n.tr("Ouvrir"); onClicked: InstallerState.openPath(InstallerState.home + "/.config/hypr") } }
        IRow { icon: "settings/launchpad.svg"; title: I18n.tr("Dossier du shell"); subtitle: "~/.config/quickshell/lickintosh"; IButton { text: I18n.tr("Ouvrir"); onClicked: InstallerState.openPath(InstallerState.shellInstallDir) } }
        IRow { icon: "settings/dock.svg"; title: I18n.tr("Sauvegardes"); subtitle: I18n.tr("Où les mises à jour et la désinstallation gardent les anciennes versions"); IButton { text: I18n.tr("Ouvrir"); onClicked: InstallerState.openPath(InstallerState.dataDir + "/backups") } }
    }
}
