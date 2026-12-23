import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "NowPlaying.js" as NowPlaying

// The panel: the cover the colour comes from, the two names beside it, and the
// cover's own colour drifting behind both.
//
// Nothing here is a control. The cover is the play/pause button, a middle
// click skips, and the background says which of the two states the track is in
// — so the panel is a picture of what is playing rather than a remote.
Panel {
  id: root
  moduleName: "shienze.media"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null

  // Everything is read live off the widget: one player, one palette, and the
  // bar and the panel can never disagree about either.
  readonly property string title: hostWidget ? hostWidget.title : ""
  readonly property string artist: hostWidget ? hostWidget.artist : ""
  readonly property string artUrl: hostWidget ? hostWidget.artUrl : ""
  readonly property bool playing: hostWidget ? hostWidget.playing === true : false
  readonly property color accent: hostWidget ? hostWidget.accentColor : Commons.Color.accent
  readonly property real chroma: hostWidget ? hostWidget.accentChroma : 0.4

  // One source pixel of the sleeve is one device pixel. Style.space() would
  // scale the cover with the theme's spacing, which is what made a 128 px
  // MPRIS sleeve blurry on a scaled display; the cover is the one size that
  // must not scale. The words keep their size beside it.
  readonly property real screenScale: card && card.screen ? card.screen.devicePixelRatio : 1
  readonly property int coverSize: Math.max(48, Math.round(128 / screenScale))
  readonly property int rowSpacing: Style.space(12)

  // One ease for the whole panel: the artwork, the words and the surface all
  // travel to the next track's colour together instead of the text snapping
  // while the backdrop is still on its way.
  property color liveAccent: accent
  Behavior on liveAccent {
    ColorAnimation { duration: Style.duration(560); easing.type: Easing.OutCubic }
  }
  property real liveChroma: chroma
  Behavior on liveChroma {
    NumberAnimation { duration: Style.duration(560); easing.type: Easing.OutCubic }
  }

  // NowPlaying's accent, exactly as artworkTrackColor() returns it: the panel's
  // words are the same colour the bar label and the progress bars use.
  readonly property color titleColor: liveAccent
  readonly property color subColor: liveAccent
  readonly property color emptyFill: hostWidget && hostWidget.bar
    ? Style.normalFillFor(hostWidget.bar.foreground, Commons.Color.accent)
    : Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)

  function act(name) {
    if (hostWidget && typeof hostWidget.act === "function") return hostWidget.act(name)
    return false
  }

  // KeyboardPanel pins a card to the screen edge for a widget in the bar's
  // left or right section. This card belongs to its own icon wherever the
  // widget sits, so the bar the card sees reports no section edge; popout
  // coordination, geometry and click forwarding still go to the real bar.
  QtObject {
    id: panelBar

    property var real: root.bar
    readonly property string position: real ? real.position : "top"
    readonly property var layoutConfig: real ? real.layoutConfig : null
    readonly property var activePopout: real ? real.activePopout : null
    readonly property real barSize: real ? real.barSize : 0
    readonly property var clickTargets: real ? real.clickTargets : null

    function barSizeFor(screenName) {
      return real && typeof real.barSizeFor === "function" ? real.barSizeFor(screenName) : barSize
    }
    function popoutAlignOf(owner) { return "" }
    function requestPopout(owner) { if (real && real.requestPopout) real.requestPopout(owner) }
    function releasePopout(owner) { if (real && real.releasePopout) real.releasePopout(owner) }
    function notePopoutCard(card) { if (real && real.notePopoutCard) real.notePopoutCard(card) }
    function popoutCardFor(owner) { return real && real.popoutCardFor ? real.popoutCardFor(owner) : null }
    function targetBelongsToWindow(target, win) {
      return real && real.targetBelongsToWindow ? real.targetBelongsToWindow(target, win) : true
    }
  }

  KeyboardPanel {
    id: card
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: panelBar
    open: root.opened
    // The card follows the words: its width is the cover plus the longest
    // of the title and artist, so neither line is ever elided.
    contentWidth: card.fittedContentWidth(row.implicitWidth + 2 * card.padding
      + Border.left(card.borderSpec) + Border.right(card.borderSpec))
    contentHeight: card.fittedContentHeight(root.coverSize)

    // The cover is drawn inside the card's border, so the theme still frames
    // the panel; the backdrop stops at the frame and never covers it.
    readonly property real frame: Border.top(card.borderSpec)

    MeshBackdrop {
      anchors.fill: parent
      // One hair inside the frame: a rounded theme shows its own corner
      // instead of the surface squaring it off, and a square theme shows
      // nothing at all.
      anchors.margins: -card.padding + card.frame + Math.max(1, Style.space(1))
      source: root.artUrl
      accent: root.liveAccent
      chroma: root.liveChroma
      flowing: root.playing && root.opened
      z: -1
    }

    // Middle-click anywhere on the panel skips; left stays with the cover, so
    // the two verbs never fight over the same hit area.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.MiddleButton
      onClicked: root.act("next")
    }

    Row {
      id: row
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: implicitWidth
      height: root.coverSize
      spacing: root.rowSpacing

      // ------------------------------------------------------------ cover
      Item {
        width: root.coverSize
        height: root.coverSize

        Item {
          id: coverFrame
          anchors.fill: parent

          // Stopped, the cover steps back: one ring smaller and a shade
          // quieter. That and the frozen backdrop are the whole play/pause
          // affordance, and they are the only thing a click moves — no press
          // state on top, or the cover dips twice on its way down.
          //
          // Nothing happens on hover either: the cover is artwork, and
          // artwork that grows under the cursor reads as a button instead of
          // a sleeve.
          readonly property real resting: root.playing ? 1 : 0.85

          scale: resting
          opacity: root.playing ? 1 : 0.78

          Behavior on scale {
            NumberAnimation {
              duration: Style.duration(260)
              easing.type: Easing.Bezier
              easing.bezierCurve: Style.easeOut
            }
          }
          Behavior on opacity {
            NumberAnimation { duration: Style.duration(260) }
          }

          // The sleeve is square: no mask, no radius. The card's own frame is
          // the only rounding around it.
          Item {
            id: artClip
            anchors.fill: parent

            Rectangle {
              anchors.fill: parent
              color: root.emptyFill
            }

            Image {
              id: artA
              anchors.fill: parent
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
              smooth: true
              sourceSize.width: Math.max(64, Math.round(coverFrame.width * root.screenScale))
              sourceSize.height: Math.max(64, Math.round(coverFrame.width * root.screenScale))
              opacity: artStack.showA && status === Image.Ready ? 1 : 0
              Behavior on opacity {
                NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic }
              }
              onStatusChanged: artStack.settle()
            }

            Image {
              id: artB
              anchors.fill: parent
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: false
              smooth: true
              sourceSize.width: Math.max(64, Math.round(coverFrame.width * root.screenScale))
              sourceSize.height: Math.max(64, Math.round(coverFrame.width * root.screenScale))
              opacity: !artStack.showA && status === Image.Ready ? 1 : 0
              Behavior on opacity {
                NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutCubic }
              }
              onStatusChanged: artStack.settle()
            }

            Text {
              anchors.centerIn: parent
              visible: artA.status !== Image.Ready && artB.status !== Image.Ready
              text: "󰝚"
              color: root.subColor
              font.family: Style.font.family
              font.pixelSize: Style.font.displayLarge
            }
          }

          QtObject {
            id: artStack
            property bool showA: true
            property string shownUrl: ""

            function load(url) {
              if (url === shownUrl) return
              shownUrl = url
              var incoming = showA ? artB : artA
              if (incoming.source !== url) incoming.source = url
            }

            function settle() {
              var incoming = showA ? artB : artA
              if (incoming.status === Image.Ready && String(incoming.source) === shownUrl)
                showA = !showA
            }
          }

          onWidthChanged: artStack.load(root.artUrl)

          // Left plays and pauses, middle skips — the same two verbs as the
          // chip, so the panel never teaches a gesture the bar does not have.
          MouseArea {
            id: press
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: root.act("playPause")
          }
        }
      }

      // ------------------------------------------------------------- names
      // Two lines beside the sleeve: the title first, the artist under it.
      // The name of the thing reads before the name of who made it, and the
      // two weights say so. Both rise into place on a change.
      Column {
        id: names
        width: implicitWidth
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(5)

        Text {
          id: titleText
          textFormat: Text.PlainText
          width: implicitWidth
          text: root.title
          color: root.titleColor
          font.family: Style.font.family
          font.pixelSize: Style.font.title + Style.space(1)
          font.weight: Font.DemiBold
          horizontalAlignment: Text.AlignLeft
          // One line beside the sleeve, as wide as the title needs; the
          // artist gets the second line.
          wrapMode: Text.NoWrap
          maximumLineCount: 1

          property real rise: 0
          transform: Translate { y: titleText.rise }

          onTextChanged: titleIn.restart()
        }

        Text {
          id: artistText
          textFormat: Text.PlainText
          width: implicitWidth
          text: root.artist
          color: root.subColor
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle - Style.space(1)
          font.weight: Font.Normal
          font.letterSpacing: 0.3
          horizontalAlignment: Text.AlignLeft
          wrapMode: Text.NoWrap
          maximumLineCount: 1
          visible: text !== ""

          property real rise: 0
          transform: Translate { y: artistText.rise }

          onTextChanged: artistIn.restart()
        }
      }
    }
  }

  ParallelAnimation {
    id: titleIn
    NumberAnimation {
      target: titleText; property: "opacity"
      from: 0; to: 1; duration: Style.duration(300)
      easing.type: Easing.OutCubic
    }
    NumberAnimation {
      target: titleText; property: "rise"
      from: Style.space(6); to: 0; duration: Style.duration(340)
      easing.type: Easing.OutCubic
    }
  }

  ParallelAnimation {
    id: artistIn
    NumberAnimation {
      target: artistText; property: "opacity"
      from: 0; to: 1; duration: Style.duration(380)
      easing.type: Easing.OutCubic
    }
    NumberAnimation {
      target: artistText; property: "rise"
      from: Style.space(8); to: 0; duration: Style.duration(420)
      easing.type: Easing.OutCubic
    }
  }

  // The incoming cover is requested whenever the panel has one to show, and
  // the stack flips as soon as it has decoded.
  onArtUrlChanged: artStack.load(artUrl)
  Component.onCompleted: artStack.load(artUrl)

}
