import QtQuick

// Smooth history chart: a soft gradient area under a 2 px line, a dot at
// the latest value. New samples come in from the right; `capacity` samples
// fill the width. The scale is 0..100, shrunk to 0..50 or 0..75 when the
// values stay low, so a quiet CPU isn't a flat line on the floor.
Item {
    id: root

    property var values: []
    property color color: "#0A84FF"
    property int capacity: 40

    readonly property real scaleMax: {
        var m = 0
        for (var i = 0; i < root.values.length; i++) m = Math.max(m, root.values[i])
        return m <= 40 ? 50 : m <= 65 ? 75 : 100
    }

    onValuesChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    // Gridline at the top of the scale, with its value.
    Rectangle {
        width: parent.width
        height: 1
        color: Qt.rgba(1, 1, 1, 0.07)
    }
    IText {
        anchors.right: parent.right
        anchors.bottom: parent.top
        anchors.bottomMargin: 2
        rounded: true
        text: root.scaleMax + "%"
        color: "#5A5A5E"
        font.pixelSize: 9
    }
    Rectangle {
        y: parent.height / 2
        width: parent.width
        height: 1
        color: Qt.rgba(1, 1, 1, 0.04)
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        anchors.topMargin: -4      // room for the end dot's halo
        antialiasing: true

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var v = root.values
            var n = v.length
            if (n < 2) return

            var top = 4
            var h = height - top
            var step = width / Math.max(1, root.capacity - 1)
            var xs = [], ys = []
            for (var i = 0; i < n; i++) {
                xs.push(width - (n - 1 - i) * step)
                ys.push(top + h - h * Math.min(1, Math.max(0, v[i] / root.scaleMax)))
            }

            function trace() {
                ctx.moveTo(xs[0], ys[0])
                for (var j = 1; j < n; j++) {
                    var mx = (xs[j - 1] + xs[j]) / 2
                    var my = (ys[j - 1] + ys[j]) / 2
                    ctx.quadraticCurveTo(xs[j - 1], ys[j - 1], mx, my)
                }
                ctx.lineTo(xs[n - 1], ys[n - 1])
            }

            var c = root.color
            var grad = ctx.createLinearGradient(0, top, 0, height)
            grad.addColorStop(0, Qt.rgba(c.r, c.g, c.b, 0.42))
            grad.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 0.0))

            ctx.beginPath()
            trace()
            ctx.lineTo(xs[n - 1], height)
            ctx.lineTo(xs[0], height)
            ctx.closePath()
            ctx.fillStyle = grad
            ctx.fill()

            ctx.beginPath()
            trace()
            ctx.strokeStyle = c
            ctx.lineWidth = 2
            ctx.lineJoin = "round"
            ctx.lineCap = "round"
            ctx.stroke()

            var ex = xs[n - 1] - 3.5, ey = ys[n - 1]
            ctx.beginPath()
            ctx.arc(ex, ey, 7, 0, Math.PI * 2)
            ctx.fillStyle = Qt.rgba(c.r, c.g, c.b, 0.25)
            ctx.fill()
            ctx.beginPath()
            ctx.arc(ex, ey, 3.5, 0, Math.PI * 2)
            ctx.fillStyle = c
            ctx.fill()
        }
    }
}
