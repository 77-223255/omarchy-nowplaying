import QtQuick
import qs.Commons

// The panel's living surface: the sleeve itself, warped and layered until it
// is light rather than a picture.
//
// The fragment shader is amlbg's pipeline — three layers at amlbg's scales,
// spins and scrims, its white scrim, its hue grade, its ordered dither. See
// shaders/mesh.frag, and the notices at the top of it.
Item {
  id: root

  // A url, not a string: everything stored and compared below is a QUrl, and
  // a raw string would compare unequal to its own canonical spelling.
  property url source
  property color accent: "#8a8a8a"
  property real chroma: 0.4
  property bool flowing: true

  // How far amlbg's translated layers travel, and how much of the mesh warp
  // to apply. Both are 1 for the faithful composition; a portrait panel can
  // dial the translation back without losing the drift.
  property real shift: 1.0
  property real warp: 1.0

  // NowPlaying's full-screen tuning: the busier the cover, the heavier the scrim
  // over it (blackScrim = clamp(0.28 + chroma·0.36, 0.28, 0.62)).
  readonly property real scrim: Math.max(0.28, Math.min(0.62, 0.28 + chroma * 0.36))

  // NowPlaying advances amlbg's clock by 1.35× real time and renders at 60 fps.
  // The clock counts up without a loop point, because the drift never repeats
  // and a restart would cut the surface back to where it began.
  readonly property real speed: 1.35
  property real clock: 0
  Timer {
    interval: 16
    repeat: true
    running: root.flowing && !Style.reduceMotion
    onTriggered: root.clock += interval / 1000.0 * root.speed
  }

  clip: true

  // Shown until the first sleeve arrives, and never again: from then on the
  // surface is the artwork.
  Rectangle {
    anchors.fill: parent
    color: root.accent
    z: 0
  }

  // Two copies of the sleeve at thumbnail size, so a track change can cross
  // in the surface as well as in the artwork. They are layered items rather
  // than ShaderEffectSources: a source with live:false never picked up an
  // image that arrived after it was created inside the popup, and the surface
  // stayed whiteScrim-over-black. A layered item at 8×8 is the cheap blur:
  // amlbg renders into a quarter-resolution target and then blurs it with a
  // 120–160 px gaussian, which at this panel's size leaves about six samples
  // across the surface. Linear filtering of an 8×8 sleeve is the same kind of
  // low-pass, and it renders with the scene.
  //
  // They sit under the shader, which is opaque, so the thumbnails never show.
  Item {
    id: tinyA
    width: 8
    height: 8
    z: -1
    layer.enabled: true
    layer.smooth: true

    Image {
      id: artA
      anchors.fill: parent
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      smooth: true
      sourceSize.width: 8
      sourceSize.height: 8
      onStatusChanged: stack.settle()
    }
  }

  Item {
    id: tinyB
    width: 8
    height: 8
    z: -1
    layer.enabled: true
    layer.smooth: true

    Image {
      id: artB
      anchors.fill: parent
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      smooth: true
      sourceSize.width: 8
      sourceSize.height: 8
      onStatusChanged: stack.settle()
    }
  }

  // Slot bookkeeping. `frontIsA` is the slot at full weight — the one the
  // shader reads when nothing is crossing — and it only moves when a fade has
  // finished (or at once, for the first sleeve or with animation turned off).
  // A load therefore always lands in the slot nobody is looking at, even if it
  // arrives in the middle of a fade: it waits in `queuedUrl` instead of
  // overwriting the outgoing sleeve. Two changes inside one fade keep the
  // latest; the one in between is dropped, which is what the ear expects.
  //
  // Every comparison between stored slots goes through `same()`: a `url`
  // property reads back as a QUrl object, so `=== ""` is false even when empty.
  QtObject {
    id: stack
    property url wantedUrl
    property url shownUrl
    property url queuedUrl
    property bool frontIsA: true
    property bool pendingIsA: true

    function same(a, b) {
      return String(a) === String(b)
    }

    function load(url) {
      if (same(url, "")) return
      if (same(wantedUrl, url)) {
        // Nothing new to fetch; drop anything a fade was holding for later.
        queuedUrl = ""
        return
      }
      if (crossfade.running) {
        queuedUrl = url
        return
      }
      start(url)
    }

    function start(url) {
      if (same(url, "")) return
      // The first sleeve goes into the slot the shader already reads, so the
      // panel opens on artwork rather than fading up from an empty one.
      var first = same(shownUrl, "")
      pendingIsA = first ? frontIsA : !frontIsA
      var slot = pendingIsA ? artA : artB
      wantedUrl = url
      // A slot still holding this very sleeve from two tracks ago would not
      // emit Ready again, so settle it here instead of waiting.
      if (!same(slot.source, url)) slot.source = url
      if (slot.status === Image.Ready) settle()
    }

    function settle() {
      var incoming = pendingIsA ? artA : artB
      if (incoming.status === Image.Error) {
        // Empty the slot as well: a QQuickImage will not re-decode the same
        // URL after an error, so leaving it there would latch the failure.
        incoming.source = ""
        wantedUrl = ""
        return
      }
      if (incoming.status !== Image.Ready) return
      if (!same(incoming.source, wantedUrl)) return
      // The slot may already hold the sleeve on screen (a track that came
      // back, or one that never changed): take it as it is rather than fading
      // two identical textures for half a second.
      if (same(incoming.source, shownUrl)) {
        shownUrl = incoming.source
        frontIsA = pendingIsA
        mesh.uMix = frontIsA ? 1 : 0
        drain()
        return
      }

      shownUrl = incoming.source
      if (pendingIsA === frontIsA || Style.reduceMotion) {
        // First art, or animation turned off: straight to it.
        frontIsA = pendingIsA
        mesh.uMix = frontIsA ? 1 : 0
        drain()
        return
      }
      crossfade.to = pendingIsA ? 1 : 0
      crossfade.restart()
    }

    function drain() {
      if (same(queuedUrl, "")) return
      var next = queuedUrl
      queuedUrl = ""
      // Only chase it if it is still the sleeve the player is on.
      Qt.callLater(function() {
        if (same(root.source, next)) stack.load(next)
      })
    }
  }

  // The new sleeve dissolves in over the old one, which keeps its weight
  // until this finishes.
  NumberAnimation {
    id: crossfade
    target: mesh
    property: "uMix"
    duration: Style.duration(800)
    easing.type: Easing.OutCubic
    onFinished: {
      stack.frontIsA = stack.pendingIsA
      stack.drain()
    }
  }

  ShaderEffect {
    id: mesh
    anchors.fill: parent
    z: 1

    // Nothing to show until the first sleeve lands; the fallback covers that.
    visible: String(stack.shownUrl) !== ""

    // Fixed roles: uArtwork is A and uArtworkPrev is B, and uMix is how much
    // A is in the picture.
    property var uArtwork: tinyA
    property var uArtworkPrev: tinyB
    property real uMix: 1
    property real uTime: root.clock
    property real uAspect: height > 0 ? width / height : 1.0
    property real uScrim: root.scrim
    // amlbg's own base saturation (2.4, from j() on the exciting path) times
    // NowPlaying's saturationScale. The panel is landscape now, so this is the same
    // value NowPlaying's full-screen player uses.
    property real uSaturation: 2.4 * 1.9
    property real uWhiteScrim: 0.1
    property real uBrightness: 1.02
    property real uContrast: 1.0
    property real uGrade: 1.0
    property real uDither: 1.0 / 255.0
    property real uShift: root.shift
    property real uWarp: root.warp

    fragmentShader: Qt.resolvedUrl("shaders/mesh.frag.qsb")
  }

  onSourceChanged: stack.load(source)
  Component.onCompleted: stack.load(source)
}
