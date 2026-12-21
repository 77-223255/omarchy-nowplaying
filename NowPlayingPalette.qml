import QtQuick
import "NowPlaying.js" as NowPlaying

// Samples a cover down to 24×24 and reads the colour out of it.
//
// The cover is drawn into a canvas the size of a thumbnail and its pixels are
// read back, which is the only way QML exposes image data. A URL that has not
// finished loading draws nothing rather than failing, so a sample with too
// few opaque pixels is a miss and is retried until the image arrives or the
// attempts run out — the theme accent covers the rest.
Item {
  id: root

  property string source: ""
  property color fallback: "#888888"

  property color accent: fallback
  property real coverLum: 0.5
  property real coverChroma: 0.4
  property bool sampled: false

  readonly property bool hasSource: String(source) !== ""

  onSourceChanged: restart()
  onFallbackChanged: if (!sampled) accent = fallback

  function restart() {
    sampled = false
    accent = fallback
    tries = 0
    retry.stop()
    if (!hasSource) return
    Qt.callLater(attempt)
  }

  property int tries: 0
  readonly property int maxTries: 40

  function attempt() {
    if (!hasSource || sampled || tries >= maxTries) return
    tries++
    canvas.requestPaint()
  }

  Timer {
    id: retry
    interval: 150
    repeat: true
    running: root.hasSource && !root.sampled && root.tries < root.maxTries
    onTriggered: root.attempt()
  }

  Canvas {
    id: canvas
    width: 24
    height: 24
    // Kept in the scene so it paints, but out of the layout and out of sight.
    x: -1000
    y: -1000
    opacity: 0
    renderStrategy: Canvas.Cooperative

    property var imageData: null

    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)

      try {
        ctx.drawImage(root.source, 0, 0, width, height)
      } catch (e) {
        return
      }

      var data
      try {
        data = ctx.getImageData(0, 0, width, height).data
      } catch (e2) {
        return
      }

      var opaque = 0
      for (var i = 3; i < data.length; i += 4)
        if (data[i] >= 128) opaque++
      // An empty canvas means the image is still on its way.
      if (opaque < width * height * 0.5) return

      var accentRgb = NowPlaying.trackRgb(data, NowPlaying.hexToRgb(root.fallback.toString()))
      var stats = NowPlaying.coverStats(data)

      root.accent = Qt.rgba(accentRgb.r / 255, accentRgb.g / 255, accentRgb.b / 255, 1)
      root.coverLum = stats.lum
      root.coverChroma = stats.chroma
      root.sampled = true
    }
  }

  Component.onCompleted: if (hasSource) restart()
}
