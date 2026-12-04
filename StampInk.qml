import QtQuick
import qs.Commons
import "Ink.js" as Ink

// A rubber stamp's mark on the paper. strike() presses it down: a shadow
// gathers, the rubber meets the paper, and the ink is there. lift() takes
// it away again.
Item {
  id: root

  property string name: ""
  property string seed: ""
  property string paperName: "airmail"
  property string word: ""
  property string family: Style.font.family
  property real size: 110
  property bool interactive: false
  signal lifted()
  signal clicked()

  readonly property var bx: Ink.box(name, size)
  width: bx.w
  height: bx.h
  // kept visible while it has a stamp: a hidden Canvas drops its paint, and
  // the mark is often painted just before it fades in
  visible: Ink.valid(name)
  rotation: Ink.tilt(name, seed)

  function strike() {
    liftAnim.stop()
    mark.requestPaint()
    strikeAnim.restart()
  }
  function lift() { strikeAnim.stop(); liftAnim.restart() }
  // one more firm press on a mark already there: the hand comes down, the
  // rubber squashes a little, and the ink darkens for a moment
  function press() {
    if (!Ink.valid(name)) return
    liftAnim.stop(); strikeAnim.stop()
    mark.opacity = 1
    pressAnim.restart()
  }

  Canvas {
    id: mark
    anchors.fill: parent
    renderStrategy: Canvas.Cooperative
    onVisibleChanged: if (visible) Qt.callLater(requestPaint)
    onWidthChanged: Qt.callLater(requestPaint)
    onHeightChanged: Qt.callLater(requestPaint)
    onAvailableChanged: if (available) Qt.callLater(requestPaint)
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      if (width < 2 || height < 2 || !Ink.valid(root.name)) return
      Ink.paint(ctx, width / 2, height / 2, root.size, root.name, { seed: root.seed, paper: root.paperName, word: root.word, family: root.family })
    }
  }
  onNameChanged: mark.requestPaint()
  onSeedChanged: mark.requestPaint()
  onPaperNameChanged: mark.requestPaint()
  onWordChanged: mark.requestPaint()
  onSizeChanged: mark.requestPaint()

  // the hand's shadow before the rubber lands
  Rectangle {
    id: hand
    anchors.centerIn: parent
    width: parent.width * 0.9
    height: parent.height * 0.8
    radius: height / 2
    color: "black"
    opacity: 0
    scale: 1.2
  }

  SequentialAnimation {
    id: strikeAnim
    ParallelAnimation {
      NumberAnimation { target: mark; property: "opacity"; to: 0; duration: 0 }
      NumberAnimation { target: hand; property: "opacity"; from: 0; to: 0.12; duration: Style.duration(110); easing.type: Easing.OutCubic }
      NumberAnimation { target: hand; property: "scale"; from: 1.25; to: 1.0; duration: Style.duration(110); easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
      NumberAnimation { target: hand; property: "opacity"; to: 0; duration: Style.duration(140); easing.type: Easing.OutCubic }
      NumberAnimation { target: mark; property: "opacity"; from: 0.55; to: 1; duration: Style.duration(90); easing.type: Easing.OutCubic }
      NumberAnimation { target: mark; property: "scale"; from: 1.06; to: 1; duration: Style.duration(160); easing.type: Easing.OutBack; easing.overshoot: 2.2 }
    }
  }
  SequentialAnimation {
    id: pressAnim
    ParallelAnimation {
      NumberAnimation { target: hand; property: "opacity"; from: 0; to: 0.16; duration: Style.duration(120); easing.type: Easing.OutCubic }
      NumberAnimation { target: hand; property: "scale"; from: 1.3; to: 1.0; duration: Style.duration(120); easing.type: Easing.OutCubic }
      NumberAnimation { target: mark; property: "scale"; to: 0.95; duration: Style.duration(120); easing.type: Easing.OutCubic }
    }
    ParallelAnimation {
      NumberAnimation { target: hand; property: "opacity"; to: 0; duration: Style.duration(200); easing.type: Easing.OutCubic }
      NumberAnimation { target: mark; property: "scale"; to: 1; duration: Style.duration(220); easing.type: Easing.OutBack; easing.overshoot: 2.6 }
    }
  }
  SequentialAnimation {
    id: liftAnim
    ParallelAnimation {
      NumberAnimation { target: mark; property: "opacity"; to: 0; duration: Style.duration(200); easing.type: Easing.OutCubic }
      NumberAnimation { target: mark; property: "scale"; to: 1.04; duration: Style.duration(200); easing.type: Easing.OutCubic }
    }
    ScriptAction { script: { mark.scale = 1; mark.opacity = 1; root.lifted() } }
  }

  MouseArea {
    anchors.fill: parent
    enabled: root.interactive
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
