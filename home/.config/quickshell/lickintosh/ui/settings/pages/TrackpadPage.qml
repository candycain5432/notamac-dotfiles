import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.ui.settings.widgets

// Settings -> Trackpad. tools/trackpad.sh reads the live Hyprland value and
// saves changes to hyprlua/trackpad.lua (loaded by input.lua).
ContentPage {
    id: root

    readonly property string tool: Quickshell.shellPath("tools/trackpad.sh")
    property bool loaded: false
    property bool whileTyping: false

    function _read() {
        _getProc.running = true
    }

    Component.onCompleted: root._read()

    Process {
        id: _getProc
        command: ["sh", root.tool, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.whileTyping = text.trim() === "true"
                root.loaded = true
            }
        }
    }

    Process {
        id: _setProc
        // Show what Hyprland actually has afterwards, in case saving failed.
        onExited: root._read()
    }

    ContentSection {
        title: I18n.tr("Saisie")

        ConfigSwitch {
            text: I18n.tr("Utiliser le trackpad pendant la saisie")
            description: I18n.tr("Le pointeur bouge et clique pendant que tu tapes. Désactivé, le trackpad se met en pause un instant quand tu tapes, pour que ta paume ne clique pas par accident.")
            enabled: root.loaded && !_setProc.running
            checked: root.whileTyping
            onToggled: function(v) {
                root.whileTyping = v
                _setProc.command = ["sh", root.tool, "set", v ? "true" : "false"]
                _setProc.running = true
            }
        }
    }
}
