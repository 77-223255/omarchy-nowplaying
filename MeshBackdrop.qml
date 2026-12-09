import QtQuick
import qs.Commons

// The panel's living surface: the sleeve itself, warped and layered until it
// is light rather than a picture.
//
// The fragment shader is amlbg's pipeline — three quads at amlbg's scales,
// spins and scrims, its white scrim, its hue grade, its ordered dither. See
// shaders/mesh.frag, and the notices at the top of it.
Item {
  id: root

  property string source: ""
  property color accent: "#8a8a8a"
  property real chroma: 0.4
  property bool flowing: true

  // hush's full-screen tuning: the busier the cover, the heavier the scrim
  // over it (blackScrim = clamp(0.28 + chroma·0.36, 0.28, 0.62)).
  readonly property real scrim: Math.max(0.28, Math.min(0.62, 0.28 + chroma * 0.36))

  // amlbg's clock is in seconds, and its layer periods are 120 / 70 / 90 of
  // them. It counts up without a loop point, because the drift never repeats
  // and a restart would cut the surface back to where it began.
  property real clock: 0
  Timer {
    interval: 33
    repeat: true
    running: root.flowing && !Style.reduceMotion
    onTriggered: root.clock += interval / 1000.0
  }

  clip: true

  // Two copies of the sleeve at thumbnail size, so a track change is a
  // cross-fade on the surface as well as on the artwork.
  //
  // They are layered items rather than ShaderEffectSources: a source with
  // live:false never picked up an image that arrived after it was created in
  // this popup, and the surface stayed whiteScrim-over-black. A layered item
  // at 24×24 is the same cheap blur — it is what linear filtering up to the
  // card size turns a photograph into — and it renders with the scene.
  Item {
    id: tinyA
    width: 24
    height: 24
    x: 0
    y: 0
    // Behind the fallback rectangle: the layer still renders, the thumbnail
    // never shows.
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
      onStatusChanged: stack.settle()
    }
  }

  Item {
    id: tinyB
    width: 24
    height: 24
    x: 0
    y: 0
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
      onStatusChanged: stack.settle()
    }
  }

  QtObject {
    id: stack
    property url wantedUrl
    property url shownUrl
    // Which slot the shader reads once the current fade settles, and which
    // slot the art that is loading belongs to.
    property bool shownIsA: true
    property bool pendingIsA: true

    function load(url) {
      if (url === "") return
      if (String(wantedUrl) === url) return
      // The first sleeve goes into the slot the shader already reads, so the
      // panel opens on artwork rather than fading up from the empty one. Every
      // later one goes into the other slot, and the fade crosses to it.
      var first = String(shownUrl) === ""
      pendingIsA = first ? shownIsA : !shownIsA
      var slot = pendingIsA ? artA : artB
      slot.source = url
      wantedUrl = slot.source
    }

    function settle() {
      var incoming = pendingIsA ? artA : artB
      if (incoming.status !== Image.Ready) return
      if (incoming.source !== wantedUrl) return
      if (incoming.source === shownUrl) return

      shownUrl = incoming.source
      if (pendingIsA === shownIsA) {
        // First art: already in front, nothing to cross.
        mesh.uMix = shownIsA ? 1 : 0
        return
      }
      crossfade.to = pendingIsA ? 1 : 0
      crossfade.restart()
      shownIsA = pendingIsA
    }
  }

  // The new sleeve dissolves in over the old one, which stays on screen until
  // this finishes.
  NumberAnimation {
    id: crossfade
    target: mesh
    property: "uMix"
    duration: 480
    easing.type: Easing.OutCubic
  }

  ShaderEffect {
    id: mesh
    anchors.fill: parent
    z: 1
    // Nothing to show until the first sleeve lands; the fallback covers that.
    visible: String(stack.shownUrl) !== ""

    // Fixed roles: uArtwork is A, uArtworkPrev is B, and uMix says how much B.
    // Nothing swaps underneath, so no frame can show an empty slot.
    property var uArtwork: tinyA
    property var uArtworkPrev: tinyB
    property real uMix: 1
    property real uTime: root.clock
    property real uAspect: height > 0 ? width / height : 1.0
    property real uScrim: root.scrim
    // amlbg's own base saturation (2.4, from j() on the exciting path) times
    // hush's saturationScale.
    property real uSaturation: 2.4 * 1.9
    property real uWhiteScrim: 0.1
    property real uBrightness: 1.02
    property real uContrast: 1.0
    property real uGrade: 1.0
    property real uDither: 1.0 / 255.0

    fragmentShader: Qt.resolvedUrl("shaders/mesh.frag.qsb")
  }

  onSourceChanged: stack.load(source)
  Component.onCompleted: stack.load(source)
}
