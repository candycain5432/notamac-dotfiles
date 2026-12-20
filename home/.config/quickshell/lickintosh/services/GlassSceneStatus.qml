pragma Singleton

import QtQuick
import Quickshell

// État de la scène du compositeur (plugin lickintosh-plugin) pour l'ensemble des verres.
// Chaque backdrop signale s'il reçoit la scène ou la raison pour laquelle il utilise le repli.
// Une notification est envoyée quand le repli est utilisé durablement, puis quand la scène revient.
Singleton {
    id: root

    property var issues: ({})          // clé du backdrop -> raison ("" = tout va bien)
    property bool degraded: false      // dernier état notifié
    property string lastReason: ""

    function report(key, issue) {
        var m = root.issues
        if (issue === "") delete m[key]
        else m[key] = issue
        root.issues = m
        var keys = Object.keys(m)
        root.lastReason = keys.length > 0 ? m[keys[0]] : ""
        settle.restart()
    }
    function forget(key) { report(key, "") }

    Timer {
        id: settle
        interval: 3000 // laisse le temps au plugin de répondre au démarrage / à un rechargement
        onTriggered: {
            var bad = Object.keys(root.issues).length > 0
            if (bad === root.degraded) return
            root.degraded = bad
            if (bad) {
                console.warn("verre : scène du compositeur indisponible (" + root.lastReason + "), capture classique utilisée")
                // gpu_error = this GPU/driver (NVIDIA here) can't import the plugin's buffers; permanent, and the fallback works, so don't notify
                if (root.lastReason.indexOf("gpu_error") !== -1) return
                Quickshell.execDetached(["notify-send", "-a", "Lickintosh", "-u", "normal",
                    "Glass: Hyprland plugin unavailable",
                    "Using classic capture (" + root.lastReason + "). Glass switches back to the plugin once it loads."])
            } else {
                console.log("verre : scène du compositeur active")
                Quickshell.execDetached(["notify-send", "-a", "Lickintosh", "-u", "low",
                    "Glass: Hyprland plugin active", "Capture goes through the plugin again."])
            }
        }
    }
}
