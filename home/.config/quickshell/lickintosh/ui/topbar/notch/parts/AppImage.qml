import QtQuick
import Quickshell

// An app or notification icon given as a path, a URL or an icon-theme name.
Image {
    id: root

    property string iconRef: ""

    source: {
        var r = root.iconRef
        if (!r) return ""
        if (r.startsWith("/")) return "file://" + r
        if (r.indexOf("://") !== -1) return r
        return Quickshell.iconPath(r, true)
    }
    sourceSize: Qt.size(Math.ceil(root.width * 2), Math.ceil(root.height * 2))
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    smooth: true
    mipmap: true
}
