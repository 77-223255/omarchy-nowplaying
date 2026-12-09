import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Hush.js" as Hush

// Hush — now playing for the Omarchy bar, with a panel tinted by the cover.
//
// A clone of omarchy.media: Service.qml still owns the MPRIS service the media
// keys and the OSD talk to, so those keep working. This file is only what you
// see. It reads Quickshell's MPRIS service directly rather than through the
// host's service proxy, so the chip draws whatever happens to the proxy, and
// the panel is a KeyboardPanel, the layer-shell popup a third-party plugin can
// own.
BarWidget {
  id: root
  moduleName: "shienze.media"

  // ------------------------------------------------------------------ media
  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []

  readonly property var player: {
    var best = null
    var bestScore = -1
    for (var i = 0; i < mprisPlayers.length; i++) {
      var p = mprisPlayers[i]
      if (!p) continue
      var title = p.trackTitle ? p.trackTitle : ""
      var artist = p.trackArtist ? p.trackArtist : ""
      if (!title && !artist) continue
      // A player making sound wins; then one with artwork; then the one that
      // has the most to say.
      var score = (p.isPlaying ? 8 : 0) + (p.trackArtUrl ? 2 : 0)
        + (title ? 1 : 0) + (artist ? 1 : 0)
      if (score > bestScore) {
        bestScore = score
        best = p
      }
    }
    return best
  }

  readonly property bool playing: !!player && !!player.isPlaying

  // Players blank their metadata for a moment between tracks, and some do it
  // on pause too. What was last known is kept, so a skip does not flash the
  // chip away and the panel does not close under the cursor mid-pause.
  property string heldTitle: ""
  property string heldArtist: ""
  property string heldArt: ""

  readonly property string title: player && player.trackTitle ? player.trackTitle : heldTitle
  readonly property string artist: player && player.trackArtist ? player.trackArtist : heldArtist
  // Anything but an image the engine can open is treated as no art: a stale
  // http URL from a player that has since exited would otherwise be fetched
  // by the bar.
  readonly property string artUrl: {
    var url = player && player.trackArtUrl ? String(player.trackArtUrl) : ""
    if (url === "") return heldArt
    return acceptableArt(url) ? url : ""
  }

  function acceptableArt(url) {
    return url.indexOf("file://") === 0 || url.indexOf("image://") === 0
      || url.indexOf("http://") === 0 || url.indexOf("https://") === 0
  }

  readonly property bool hasMedia: title !== "" || artist !== ""

  onTitleChanged: if (title !== "") heldTitle = title
  onArtistChanged: if (artist !== "") heldArtist = artist
  onArtUrlChanged: if (artUrl !== "") heldArt = artUrl

  function act(name) {
    if (!player) return false
    if (name === "next") {
      if (!player.canGoNext) return false
      player.next()
    } else if (name === "previous") {
      if (!player.canGoPrevious) return false
      player.previous()
    } else {
      if (!player.canTogglePlaying) return false
      player.togglePlaying()
    }
    return true
  }

  // ----------------------------------------------------------------- colour
  HushPalette {
    id: palette
    source: root.artUrl
    fallback: root.bar ? root.bar.barForeground : Commons.Color.foreground
  }

  readonly property var accentRgb: Hush.hexToRgb(palette.accent.toString())
  readonly property var foregroundRgb: Hush.hexToRgb(
    root.bar ? root.bar.barForeground.toString() : "#ffffff")

  // Shared with the panel so both are tinted from one reading of one image.
  readonly property color accentColor: palette.accent
  readonly property real accentChroma: palette.coverChroma
  readonly property real accentLum: palette.coverLum

  readonly property color titleColor: {
    var c = Hush.lift(accentRgb, 0.55, 0.96)
    return Qt.rgba(c.r / 255, c.g / 255, c.b / 255, 1)
  }
  readonly property color subColor: {
    var c = Hush.lift(accentRgb, 0.40, 0.78)
    return Qt.rgba(c.r / 255, c.g / 255, c.b / 255, 1)
  }

  // The bar keeps the theme's lightness and borrows the cover's hue, so the
  // label reads as themed text that changes with the song rather than as paint
  // laid over the bar. A paused track is tinted less: it is not the thing
  // making sound anymore.
  readonly property color labelColor: {
    var c = Hush.textTint(foregroundRgb, accentRgb, root.playing ? 0.78 : 0.5)
    return Qt.rgba(c.r / 255, c.g / 255, c.b / 255, 1)
  }
  readonly property color glyphColor: {
    var c = Hush.textTint(foregroundRgb, accentRgb, root.playing ? 0.9 : 0.45)
    return Qt.rgba(c.r / 255, c.g / 255, c.b / 255, 1)
  }

  property real maxLabelWidth: Style.space(Number(setting("maxLabelWidth", 180)))

  // A player that quits leaves its last track behind. Held metadata is for
  // covering a skip's gap, not for keeping a dead player's chip on the bar.
  Timer {
    id: releaseHeld
    interval: 4000
    running: root.player === null && (root.heldTitle !== "" || root.heldArtist !== "" || root.heldArt !== "")
    onTriggered: {
      root.heldTitle = ""
      root.heldArtist = ""
      root.heldArt = ""
    }
  }

  // ------------------------------------------------------------------- chip
  // The panel hangs off the chip, so the chip has to outlive a pause.
  visible: hasMedia || opened
  implicitWidth: hasMedia ? (chip.implicitWidth + Style.space(14)) : 0
  implicitHeight: barSize

  Item {
    id: chip
    anchors.centerIn: parent
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
      id: row
      anchors.centerIn: parent
      spacing: Style.space(6)

      Text {
        id: glyph
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: root.playing ? "󰏤" : "󰐊"
        color: root.glyphColor
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(220) }
        }
      }

      Item {
        id: scrollClip
        width: Math.min(root.maxLabelWidth, labelText.implicitWidth)
        height: glyph.height
        clip: true
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.vertical && root.title !== ""

        Text {
          id: labelText
          textFormat: Text.PlainText
          text: root.title + (root.artist ? "  ·  " + root.artist : "")
          color: root.labelColor
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
          anchors.verticalCenter: parent.verticalCenter

          property bool needsScroll: implicitWidth > scrollClip.width

          Behavior on color {
            enabled: !root.bar || root.bar.foregroundAnimationEnabled
            ColorAnimation { duration: Style.duration(220) }
          }

          // Each frame of the scroll redraws the bar, so it only runs while the
          // track is playing and this bar surface is actually visible.
          NumberAnimation on x {
            id: scrollAnim
            running: labelText.needsScroll && root.playing && root.visible && !!root.bar && !root.bar.barHidden && !root.underFullscreen && !root.bar.sessionLocked && !root.opened && !root.bar.vertical && !Style.reduceMotion
            onRunningChanged: if (!running) labelText.x = 0
            loops: Animation.Infinite
            duration: Style.duration(Math.max(6000, labelText.implicitWidth * 25))
            from: scrollClip.width
            to: -labelText.implicitWidth
            easing.type: Easing.Linear
          }
        }
      }
    }
  }

  // Left plays, right opens the panel, middle skips. The whole chip is one
  // target: a hit area that changes verb halfway across a 30px strip is a hit
  // area you have to aim at.
  MouseArea {
    id: chipHit
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: root.hasMedia ? Qt.PointingHandCursor : Qt.ArrowCursor

    onClicked: function(mouse) {
      if (!root.hasMedia) return
      if (mouse.button === Qt.RightButton) root.togglePanel()
      else if (mouse.button === Qt.MiddleButton) root.act("next")
      else root.act("playPause")
    }

    onEntered: if (root.bar) root.bar.showTooltip(root, root.hasMedia ? (root.title + (root.artist ? " — " + root.artist : "")) : "")
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  // ------------------------------------------------------------------ panel
  // The contract the bar's one-popup-at-a-time coordinator and
  // `omarchy-shell shell toggle` look for on a widget.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false

  function open() {
    if (panelLoader.item) panelLoader.item.open()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function togglePanel() {
    if (panelLoader.item) panelLoader.item.toggle()
  }

  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = chip
    if ("hostWidget" in target) target.hostWidget = root
  }

  // The panel is built once and injected with the bar; a bar rebuild (a
  // theme switch, a page of settings) hands it a new one.
  onBarChanged: Qt.callLater(injectPanel)
  onSettingsChanged: Qt.callLater(injectPanel)

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  IpcHandler {
    target: "shienze.media"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.togglePanel() }
  }
}
