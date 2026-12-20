pragma Singleton

import Quickshell
import QtQuick

Singleton {
    id: root

    // Single instance: only launch settings.qml if no copy is already running.
    // The pgrep pattern is anchored with ^ so it can't match this sh wrapper.
    function open(page) {
        var script =
            "pgrep -f '^(/usr/bin/)?quickshell -p .*/settings\\.qml' >/dev/null && exit 0; " +
            "if [ -n \"$2\" ]; then exec env LICKINTOSH_PAGE=\"$2\" quickshell -p \"$1\"; " +
            "else exec quickshell -p \"$1\"; fi"
        Quickshell.execDetached(["sh", "-c", script, "sh",
                                 Quickshell.shellDir + "/settings.qml",
                                 page ? page : ""])
    }
}
