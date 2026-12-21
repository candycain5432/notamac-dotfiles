import QtQuick

// Reads the album art's main colour (same sampling as the desktop media
// widget) and turns it into a light, saturated tint that reads on black.
Canvas {
    id: root

    property url source: ""
    property bool known: false
    property color tint: "#FFFFFF"

    property url _loaded: ""
    property int _tries: 0

    width: 16
    height: 16
    visible: false
    renderTarget: Canvas.Image

    function _startLoad() {
        if (root._loaded != "") {
            try { root.unloadImage(root._loaded) } catch (e) {}
            root._loaded = ""
        }
        if (root.source == "") {
            root.known = false
            retry.stop()
            return
        }
        root._loaded = root.source
        if (root.isImageLoaded(root.source)) root.requestPaint()
        else {
            root.loadImage(root.source)
            retry.restart()
        }
    }

    onSourceChanged: {
        root.known = false
        root._tries = 0
        retry.stop()
        root._startLoad()
    }
    Component.onCompleted: root._startLoad()
    onImageLoaded: {
        retry.stop()
        root.requestPaint()
    }

    Timer {
        id: retry
        interval: 600
        onTriggered: {
            if (root._loaded != "" && !root.isImageLoaded(root._loaded) && ++root._tries <= 8)
                root._startLoad()
        }
    }

    onPaint: {
        if (root.source == "" || root._loaded != root.source || !root.isImageLoaded(root.source)) return
        var ctx = root.getContext("2d")
        ctx.clearRect(0, 0, 16, 16)
        ctx.drawImage(root.source, 0, 0, 16, 16)
        var d = ctx.getImageData(0, 0, 16, 16).data
        var sr = 0, sg = 0, sb = 0, sw = 0
        for (var i = 0; i < d.length; i += 4) {
            var r = d[i] / 255, g = d[i + 1] / 255, b = d[i + 2] / 255
            var mx = Math.max(r, g, b), mn = Math.min(r, g, b)
            var wt = 0.05 + (mx - mn) * (mx - mn) * 4
            sr += r * wt; sg += g * wt; sb += b * wt; sw += wt
        }
        if (sw <= 0) { root.known = false; return }
        var c = Qt.rgba(sr / sw, sg / sw, sb / sw, 1)
        var s = c.hslSaturation
        if (s < 0.12) root.tint = "#E6E6E6"
        else root.tint = Qt.hsla(c.hslHue < 0 ? 0 : c.hslHue, Math.min(0.9, Math.max(0.55, s * 1.25)), 0.7, 1)
        root.known = true
    }
}
