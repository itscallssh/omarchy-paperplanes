import QtQuick
import qs.Commons
import "Flight.js" as Flight

// One plane at rest on the floor. Point at it and it stirs, as if a draught
// caught it, and tells you who sent it; click and it opens.
Item {
  id: root

  property var plane: null
  property real length: 150
  property real floorOffset: 3
  property string fromLabel: ""
  signal openRequested()
  signal hovered()

  readonly property alias hitArea: hit
  property real stir: 0              // 0 resting, 1 pointed at
  Behavior on stir { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
  property real t: 0

  readonly property real cx: width / 2
  readonly property real floorY: height - floorOffset
  readonly property real cy: floorY - length * 0.11

  FrameAnimation {
    running: root.stir > 0.01 && root.visible
    onTriggered: { root.t += frameTime; canvas.requestPaint() }
  }
  onStirChanged: canvas.requestPaint()
  onPlaneChanged: canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.fill: parent
    renderStrategy: Canvas.Cooperative
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      if (!root.plane) return
      var p = root.plane.pose
      var s = root.stir
      // pointed at, it lifts its nose and rocks a little on the wing tip
      var pose = {
        pitch: p.pitch + s * (0.1 + 0.03 * Math.sin(root.t * 5)),
        yaw: p.yaw, roll: p.roll * (1 - 0.5 * s) + s * 0.05 * Math.sin(root.t * 3.2),
        dir: p.dir, depth: 1
      }
      Flight.paintShadow(ctx, root.cx, root.floorY, root.length, root.length * 0.11 + s * root.length * 0.08, 1)
      Flight.paintPlane(ctx, root.cx, root.cy - s * root.length * 0.06, root.length, pose, root.plane.paper, 1)
      if (!root.plane.opened) {
        // an unread plane carries a small seal
        var sx = root.cx - p.dir * root.length * 0.12, sy = root.cy - root.length * 0.03 - s * root.length * 0.06
        ctx.fillStyle = "rgba(196,64,52,0.92)"
        ctx.beginPath(); ctx.arc(sx, sy, Math.max(3, root.length * 0.035), 0, Math.PI * 2); ctx.fill()
        ctx.fillStyle = "rgba(255,255,255,0.35)"
        ctx.beginPath(); ctx.arc(sx - 1, sy - 1, Math.max(1, root.length * 0.012), 0, Math.PI * 2); ctx.fill()
      }
    }
  }

  // the paper itself, and nothing around it, takes the pointer
  Item {
    id: hit
    x: root.cx - root.length * 0.6
    y: root.cy - root.length * 0.32
    width: root.length * 1.2
    height: root.floorY - y
    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: { root.stir = 1; root.hovered() }
      onExited: root.stir = 0
      onClicked: root.openRequested()
    }
  }

  Rectangle {
    id: tag
    visible: opacity > 0.01
    opacity: root.stir
    color: Qt.rgba(0.08, 0.08, 0.1, 0.82)
    radius: height / 2
    width: label.implicitWidth + 16
    height: label.implicitHeight + 6
    x: Math.max(0, Math.min(root.width - width, root.cx - width / 2))
    y: Math.max(0, root.cy - root.length * 0.42 - height)
    Text {
      id: label
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: root.fromLabel
      color: "#f4f1ea"
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
  }
}
