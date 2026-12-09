import QtQuick
import QtQuick.Effects
import qs.Commons

// The panel's living surface: the sleeve itself, warped and layered until it
// is light rather than a picture.
//
// The fragment shader is a port of amlbg's composite — the black scrim ladder,
// the luma-preserving saturation, Apple Music's hue grade, the brightness and
// the ordered dither all come from there unchanged, and the drift stands in
// for the mesh its vertices travel over. See shaders/mesh.frag.
Item {
  id: root

  property string source: ""
  property color accent: "#8a8a8a"
  property real chroma: 0.4
  property bool flowing: true
  property real radius: 0

  // amlbg's full-screen tuning, the one hush uses when the artwork owns the
  // whole surface: the busier the cover, the heavier the scrim over it.
  readonly property real scrim: Math.max(0.28, Math.min(0.62, 0.28 + chroma * 0.36))

  // One clock, stopped when the music is. It counts up without a loop point,
  // because the drift never repeats and a restart would cut the surface back
  // to where it began. Ten units a second is the speed the mesh reads as
  // flowing rather than as a still frame.
  property real clock: 0
  Timer {
    interval: 33
    repeat: true
    running: root.flowing && !Style.reduceMotion
    onTriggered: root.clock += 0.33
  }

  clip: true

  Rectangle {
    anchors.fill: parent
    color: root.accent
  }

  Image {
    id: art
    anchors.fill: parent
    source: root.source
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    smooth: true
    sourceSize.width: 384
    sourceSize.height: 384
    visible: false
  }

  ShaderEffectSource {
    id: artTexture
    sourceItem: art
    hideSource: true
    live: false
    recursive: false
    // The artwork is handed to the shader at thumbnail size on purpose: amlbg
    // blurs its mesh before it composites, and sampling a 32px texture with
    // linear filtering is the same softening for a fraction of the cost. It is
    // what turns a photograph into the light behind the panel.
    textureSize: Qt.size(24, 24)
  }

  ShaderEffect {
    id: mesh
    anchors.fill: parent
    visible: art.status === Image.Ready

    // amlbg blurs its three layers before it grades them; a fragment shader
    // cannot read its own neighbours, so the gaussian is the layer effect on
    // top of the mesh instead of a tap loop inside it.
    layer.enabled: true
    layer.effect: MultiEffect {
      blurEnabled: true
      blur: 1.0
      blurMax: 64
      blurMultiplier: 6.0
    }

    property var uArtwork: artTexture
    property real uTime: root.clock
    property real uAspect: width > 0 && height > 0 ? width / height : 1.0
    property real uScrim: root.scrim
    // amlbg's own base saturation (2.4, from j() on the exciting path) times
    // hush's full-screen saturationScale.
    property real uSaturation: 2.4 * 1.9
    property real uWhiteScrim: 0.1
    property real uBrightness: 1.02
    property real uContrast: 1.0
    property real uGrade: 1.0
    property real uDither: 1.0 / 255.0

    fragmentShader: Qt.resolvedUrl("shaders/mesh.frag.qsb")
  }
}
