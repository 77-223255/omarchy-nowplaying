import QtQuick
import QtQuick.Effects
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
  property real radius: 0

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

  // Where the card's corner cuts the surface off.
  layer.enabled: root.radius > 0
  layer.effect: MultiEffect {
    maskEnabled: true
    maskSource: cornerMask
    maskThresholdMin: 0.5
    maskSpreadAtMin: 0.05
  }

  Rectangle {
    id: cornerMask
    anchors.fill: parent
    radius: root.radius
    color: "black"
    visible: false
    layer.enabled: true
  }

  Rectangle {
    anchors.fill: parent
    radius: root.radius
    color: root.accent
  }

  // Two copies of the sleeve, so a track change is a cross-fade on the
  // surface as well as on the artwork: the incoming one decodes behind the
  // one on screen and takes over over half a second.
  Image {
    id: artA
    anchors.fill: parent
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    smooth: true
    sourceSize.width: 384
    sourceSize.height: 384
    visible: false
    onStatusChanged: stack.settle()
  }

  Image {
    id: artB
    anchors.fill: parent
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    smooth: true
    sourceSize.width: 384
    sourceSize.height: 384
    visible: false
    onStatusChanged: stack.settle()
  }

  // amlbg blurs before it composites; a 24×24 texture under linear filtering
  // is that blur for a fraction of the cost, and it is what turns a photograph
  // into the light behind the panel.
  ShaderEffectSource {
    id: texA
    sourceItem: artA
    hideSource: true
    live: false
    recursive: false
    textureSize: Qt.size(24, 24)
  }

  ShaderEffectSource {
    id: texB
    sourceItem: artB
    hideSource: true
    live: false
    recursive: false
    textureSize: Qt.size(24, 24)
  }

  QtObject {
    id: stack
    property bool showA: true
    property string shownUrl: ""
    property string wantedUrl: ""

    function load(url) {
      if (url === wantedUrl) return
      wantedUrl = url
      var incoming = showA ? artB : artA
      if (incoming.status === Image.Error) incoming.source = ""
      incoming.source = url
    }

    function settle() {
      var incoming = showA ? artB : artA
      if (incoming.status !== Image.Ready) return
      if (String(incoming.source) !== wantedUrl) return
      if (wantedUrl === shownUrl) return
      shownUrl = wantedUrl
      crossfade.restart()
    }
  }

  // The new surface fades in over the old one; when it has, the roles swap so
  // the shader always has a previous texture to mix from.
  SequentialAnimation {
    id: crossfade
    NumberAnimation { target: mesh; property: "uMix"; from: 0; to: 1; duration: 480; easing.type: Easing.OutCubic }
    ScriptAction { script: { stack.showA = !stack.showA; mesh.uMix = 1 } }
  }

  ShaderEffect {
    id: mesh
    anchors.fill: parent
    visible: artA.status === Image.Ready || artB.status === Image.Ready

    property var uArtwork: stack.showA ? texA : texB
    property var uArtworkPrev: stack.showA ? texB : texA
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
