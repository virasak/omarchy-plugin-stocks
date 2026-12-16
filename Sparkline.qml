import QtQuick
import qs.Commons

Canvas {
  id: root

  property var points: []
  property real previousClose: 0
  property color lineColor: "#3fb950"
  property color baselineColor: Qt.rgba(1, 1, 1, 0.22)
  property real lineWidth: Math.max(1.5, Style.spaceReal(1.6))
  property bool showFill: true
  property bool showBaseline: true

  onPointsChanged: requestPaint()
  onPreviousCloseChanged: requestPaint()
  onLineColorChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    var w = width
    var h = height
    if (w <= 2 || h <= 2) return

    var pts = points
    if (!pts || typeof pts.length !== "number" || pts.length < 2) return

    var minVal = Infinity
    var maxVal = -Infinity
    for (var i = 0; i < pts.length; i++) {
      var v = Number(pts[i])
      if (!isFinite(v)) continue
      if (v < minVal) minVal = v
      if (v > maxVal) maxVal = v
    }
    if (showBaseline && isFinite(previousClose) && previousClose > 0) {
      if (previousClose < minVal) minVal = previousClose
      if (previousClose > maxVal) maxVal = previousClose
    }
    if (!isFinite(minVal) || !isFinite(maxVal)) return

    var span = maxVal - minVal
    if (span <= 0) span = 1
    var padY = Math.max(2, h * 0.1)
    var usableH = Math.max(1, h - padY * 2)

    function yFor(val) {
      return padY + (1 - (val - minVal) / span) * usableH
    }

    if (showBaseline && isFinite(previousClose) && previousClose > 0) {
      var baseY = Math.round(yFor(previousClose)) + 0.5
      ctx.save()
      ctx.beginPath()
      ctx.strokeStyle = baselineColor
      ctx.lineWidth = 1
      if (ctx.setLineDash) ctx.setLineDash([3, 3])
      ctx.moveTo(0, baseY)
      ctx.lineTo(w, baseY)
      ctx.stroke()
      ctx.restore()
    }

    var stepX = w / (pts.length - 1)

    if (showFill) {
      ctx.save()
      ctx.beginPath()
      for (var j = 0; j < pts.length; j++) {
        var fx = j * stepX
        var fy = yFor(Number(pts[j]))
        if (j === 0) ctx.moveTo(fx, fy)
        else ctx.lineTo(fx, fy)
      }
      ctx.lineTo(w, h)
      ctx.lineTo(0, h)
      ctx.closePath()
      var grad = ctx.createLinearGradient(0, 0, 0, h)
      grad.addColorStop(0, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.26))
      grad.addColorStop(1, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.0))
      ctx.fillStyle = grad
      ctx.fill()
      ctx.restore()
    }

    ctx.save()
    ctx.beginPath()
    ctx.strokeStyle = lineColor
    ctx.lineWidth = lineWidth
    ctx.lineJoin = "round"
    ctx.lineCap = "round"
    for (var k = 0; k < pts.length; k++) {
      var lx = k * stepX
      var ly = yFor(Number(pts[k]))
      if (k === 0) ctx.moveTo(lx, ly)
      else ctx.lineTo(lx, ly)
    }
    ctx.stroke()
    ctx.restore()
  }
}
