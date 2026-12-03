import QtQuick
import "Flight.js" as Flight

// The air above the desktop: a plane coming in to land, or one you have just
// thrown on its way out. It draws only while something is flying.
Item {
  id: root

  property var flight: null          // {plane, plan} from the service
  property real floorY: height - 3
  signal landed(var plane)

  property real clock: 0
  property var outgoing: null        // {plan, paper}
  property real outClock: 0
  readonly property bool throwing: !!outgoing
  readonly property bool busy: !!flight || throwing

  property var puff: []
  property real puffAge: -1
  onFlightChanged: { clock = 0; puff = []; puffAge = -1; canvas.requestPaint() }

  function throwFrom(x, y, paperName, seed) {
    var plan = Flight.throwPath({ width: width, height: height, x: x, y: y, seed: seed, size: 150 * 1.15, dir: 1 })
    outClock = 0
    outgoing = { plan: plan, paper: paperName }
  }

  FrameAnimation {
    running: (root.busy || root.puffAge >= 0) && root.visible
    onTriggered: {
      var dt = Math.min(0.05, frameTime)
      if (root.puffAge >= 0) { root.puffAge += dt; if (root.puffAge > 1.2) root.puffAge = -1 }
      if (root.flight) {
        root.clock += dt
        var fi = Math.floor(root.clock * root.flight.plan.hz)
        if (root.puffAge < 0 && !root.puff.length && fi >= root.flight.plan.touchIndex) {
          var td = root.flight.plan.frames[Math.min(fi, root.flight.plan.frames.length - 1)]
          root.puff = Flight.dust(root.flight.plane.id, td.x, root.floorY, root.flight.plan.length, td.dir)
          root.puffAge = 0
        }
        if (root.clock >= root.flight.plan.duration) {
          var p = root.flight.plane
          root.landed(p)
        }
      }
      if (root.outgoing) {
        root.outClock += dt
        if (root.outClock >= root.outgoing.plan.duration) root.outgoing = null
      }
      canvas.requestPaint()
    }
  }

  Canvas {
    id: canvas
    anchors.fill: parent
    renderStrategy: Canvas.Cooperative
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var f = root.flight
      if (f) {
        var fr = f.plan.frames
        var i = Math.min(fr.length - 1, Math.floor(root.clock * f.plan.hz))
        var k = Math.min(fr.length - 1, i + 1)
        var u = root.clock * f.plan.hz - i
        var a = fr[i], b = fr[k]
        var pose = {
          x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u,
          pitch: a.pitch + (b.pitch - a.pitch) * u, yaw: a.yaw + (b.yaw - a.yaw) * u,
          roll: a.roll + (b.roll - a.roll) * u, depth: a.depth + (b.depth - a.depth) * u,
          dir: a.dir, h: a.h + (b.h - a.h) * u,
          flex: (a.flex || 0) + ((b.flex || 0) - (a.flex || 0)) * u,
          blur: (a.blur || 0) + ((b.blur || 0) - (a.blur || 0)) * u, vy: a.vy || 0
        }
        Flight.paintTrail(ctx, fr, i, f.plan.length)
        Flight.paintShadow(ctx, pose.x, root.floorY, f.plan.length, pose.h, 1)
        if (root.puffAge >= 0) Flight.paintDust(ctx, root.puff, root.puffAge)
        Flight.paintPlane(ctx, pose.x, pose.y, f.plan.length, pose, f.plane.paper, 1)
      }
      var o = root.outgoing
      if (o) {
        var of = o.plan.frames
        var j = Math.min(of.length - 1, Math.floor(root.outClock * o.plan.hz))
        Flight.paintTrail(ctx, of, j, o.plan.length)
        Flight.paintPlane(ctx, of[j].x, of[j].y, o.plan.length, of[j], o.paper, 1)
      }
    }
  }
}
