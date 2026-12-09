import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Hush.js" as Hush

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

  // The sleeve is shown at its native 128 px instead of being blown up to
  // the old 175. The words keep their size and sit beside it, so only the
  // card gets smaller: a horizontal record, not a shrunken vertical one.
  readonly property int coverSize: Style.space(128)
  readonly property int textWidth: Style.space(195)
  readonly property int rowSpacing: Style.space(14)
  readonly property int rowWidth: coverSize + rowSpacing + textWidth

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

  // hush's accent, exactly as artworkTrackColor() returns it: the panel's
  // words are the same colour the bar label and the progress bars use.
  readonly property color titleColor: liveAccent
  readonly property color subColor: liveAccent

  // The accent is a mid-light colour by construction, so a thin dark edge is
  // what keeps it legible over a bright sleeve; a genuinely dark accent gets
  // the light edge instead.
  readonly property color inkOutline: {
    var rgb = Hush.hexToRgb(liveAccent.toString())
    var a = Hush.rgbToHsl(rgb.r, rgb.g, rgb.b)
    return a.l > 0.45 ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(1, 1, 1, 0.30)
  }
  readonly property color emptyFill: hostWidget && hostWidget.bar
    ? Style.normalFillFor(hostWidget.bar.foreground, Commons.Color.accent)
    : Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)

  function act(name) {
    if (hostWidget && typeof hostWidget.act === "function") return hostWidget.act(name)
    return false
  }

  KeyboardPanel {
    id: card
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    contentWidth: card.fittedContentWidth(rowWidth + 2 * card.padding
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
      anchors.fill: parent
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

          // The sleeve's corners have to be cut, not drawn over: `clip` is
          // rectangular, so the artwork is masked with a rounded rectangle
          // instead. Rounded whatever the theme's corners are — a square
          // sleeve under a square theme reads as a screenshot, not artwork.
          readonly property real artRadius: Math.max(Style.space(14),
            Style.cornerRadius - card.frame + Style.space(6))

          Item {
            id: artClip
            anchors.fill: parent

            layer.enabled: true
            layer.effect: MultiEffect {
              maskEnabled: true
              maskSource: artMask
              maskThresholdMin: 0.5
              maskSpreadAtMin: 0.08
            }

            Rectangle {
              id: artMask
              anchors.fill: parent
              radius: coverFrame.artRadius
              color: "black"
              visible: false
              layer.enabled: true
            }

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
              sourceSize.width: Math.max(64, Math.round(coverFrame.width * 2))
              sourceSize.height: Math.max(64, Math.round(coverFrame.width * 2))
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
              sourceSize.width: Math.max(64, Math.round(coverFrame.width * 2))
              sourceSize.height: Math.max(64, Math.round(coverFrame.width * 2))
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
        width: Math.max(0, row.width - root.coverSize - row.spacing)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)

        Text {
          id: titleText
          textFormat: Text.PlainText
          width: parent.width
          text: root.title
          color: root.titleColor
          style: Text.Outline
          styleColor: root.inkOutline
          font.family: Style.font.family
          font.pixelSize: Style.font.title + Style.space(4)
          font.weight: Font.DemiBold
          horizontalAlignment: Text.AlignLeft
          // One line beside the sleeve, elided if the title is long; the
          // artist gets the second line.
          elide: Text.ElideRight
          wrapMode: Text.NoWrap
          maximumLineCount: 1

          property real rise: 0
          transform: Translate { y: titleText.rise }

          onTextChanged: titleIn.restart()
        }

        Text {
          id: artistText
          textFormat: Text.PlainText
          width: parent.width
          text: root.artist
          color: root.subColor
          style: Text.Outline
          styleColor: root.inkOutline
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.weight: Font.Normal
          font.letterSpacing: 0.3
          horizontalAlignment: Text.AlignLeft
          elide: Text.ElideRight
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
