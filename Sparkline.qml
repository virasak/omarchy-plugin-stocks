import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

Canvas {
  id: root

  property var points: []
  property real previousClose: 0
  property color lineColor: "#3fb950"
  property color baselineColor: Util.alpha(Commons.Color.popups.text, 0.22)
  property real lineWidth: Math.max(1.5, Style.spaceReal(1.6))
  property bool showFill: true
  property bool showBaseline: true

  function repaint() {
    if (visible && width > 2 && height > 2) requestPaint()
  }

  onPointsChanged: repaint()
  onPreviousCloseChanged: repaint()
  onLineColorChanged: repaint()
  onBaselineColorChanged: repaint()
  onLineWidthChanged: repaint()
  onShowFillChanged: repaint()
  onShowBaselineChanged: repaint()
  onWidthChanged: repaint()
  onHeightChanged: repaint()
  onVisibleChanged: repaint()

  onPaint: {
    const ctx = getContext("2d")
    ctx.reset()
    const w = width
    const h = height
    if (!visible || w <= 2 || h <= 2) return

    const pts = Model.filterFinitePoints(points)
    if (pts.length < 2) return

    let minVal = Infinity
    let maxVal = -Infinity
    for (let i = 0; i < pts.length; i++) {
      const v = pts[i]
      if (v < minVal) minVal = v
      if (v > maxVal) maxVal = v
    }
    if (showBaseline && isFinite(previousClose) && previousClose > 0) {
      if (previousClose < minVal) minVal = previousClose
      if (previousClose > maxVal) maxVal = previousClose
    }
    if (!isFinite(minVal) || !isFinite(maxVal)) return

    let span = maxVal - minVal
    if (span <= 0) span = 1
    const padY = Math.max(2, h * 0.1)
    const usableH = Math.max(1, h - padY * 2)

    function yFor(val) {
      return padY + (1 - (val - minVal) / span) * usableH
    }

    if (showBaseline && isFinite(previousClose) && previousClose > 0) {
      const baseY = Math.round(yFor(previousClose)) + 0.5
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

    const stepX = w / (pts.length - 1)

    if (showFill) {
      ctx.save()
      ctx.beginPath()
      for (let j = 0; j < pts.length; j++) {
        const fx = j * stepX
        const fy = yFor(pts[j])
        if (j === 0) ctx.moveTo(fx, fy)
        else ctx.lineTo(fx, fy)
      }
      ctx.lineTo(w, h)
      ctx.lineTo(0, h)
      ctx.closePath()
      const grad = ctx.createLinearGradient(0, 0, 0, h)
      grad.addColorStop(0, Util.alpha(lineColor, 0.26))
      grad.addColorStop(1, Util.alpha(lineColor, 0.0))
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
    for (let k = 0; k < pts.length; k++) {
      const lx = k * stepX
      const ly = yFor(pts[k])
      if (k === 0) ctx.moveTo(lx, ly)
      else ctx.lineTo(lx, ly)
    }
    ctx.stroke()
    ctx.restore()
  }
}
