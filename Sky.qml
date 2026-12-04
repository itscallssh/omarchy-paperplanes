import QtQuick
import "Flight.js" as Flight

// The air above the desktop: a plane coming in to land, or one you have just
// thrown on its way out. It draws only while something is flying, and only
// as much as it has to: each plane is drawn on a small canvas that travels
// with it, and its shadow and dust on another that runs along the floor.
Item {
  id: root

  property var flight: null          // {plane, plan} from the service
  property real floorY: height - 3
  signal landed(var plane)

  property real clock: 0
  property var outgoing: null        // {plan, paper, box}
  property real outClock: 0
  readonly property bool throwing: !!outgoing
  readonly property bool busy: !!flight || throwing

  property var inBox: ({ w: 1, h: 1, pad: 0 })
  property var puff: []
  property real puffAge: -1
  onFlightChanged: {
    clock = 0; puff = []; puffAge = -1
    inBox = flight ? Flight.wakeBox(flight.plan.frames, flight.plan.length) : { w: 1, h: 1, pad: 0 }
    draw()
  }

  function throwFrom(x, y, paperName, seed) {
    var plan = Flight.throwPath({ width: width, height: height, x: x, y: y, seed: seed, size: 150 * 1.15, dir: 1 })
    outClock = 0
    outgoing = { plan: plan, paper: paperName, box: Flight.wakeBox(plan.frames, plan.length) }
    draw()
  }

  function poseAt(f, clock) {
    var fr = f.plan.frames
    var i = Math.min(fr.length - 1, Math.floor(clock * f.plan.hz))
    var k = Math.min(fr.length - 1, i + 1)
    var u = Math.max(0, Math.min(1, clock * f.plan.hz - i))
    var a = fr[i], b = fr[k]
    return {
      i: i,
      x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u,
      pitch: a.pitch + (b.pitch - a.pitch) * u, yaw: a.yaw + (b.yaw - a.yaw) * u,
      roll: a.roll + (b.roll - a.roll) * u, depth: a.depth + (b.depth - a.depth) * u,
      dir: a.dir, h: a.h + (b.h - a.h) * u,
      flex: (a.flex || 0) + ((b.flex || 0) - (a.flex || 0)) * u,
      blur: (a.blur || 0) + ((b.blur || 0) - (a.blur || 0)) * u, vy: a.vy || 0
    }
  }

  // move the small canvases to where the planes are, then redraw them
  function draw() {
    if (flight) {
      var p = poseAt(flight, clock)
      var at = Flight.wakeAt(flight.plan.frames, p.i, flight.plan.length, inBox)
      inCanvas.x = at.x; inCanvas.y = at.y
      floorCanvas.x = Math.round(p.x - floorCanvas.width / 2)
      inCanvas.requestPaint()
      floorCanvas.requestPaint()
    }
    if (outgoing) {
      var o = outgoing, j = Math.min(o.plan.frames.length - 1, Math.floor(outClock * o.plan.hz))
      var at2 = Flight.wakeAt(o.plan.frames, j, o.plan.length, o.box)
      outCanvas.x = at2.x; outCanvas.y = at2.y
      outCanvas.requestPaint()
    }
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
      root.draw()
    }
  }

  // the incoming plane and its wake
  Canvas {
    id: inCanvas
    visible: !!root.flight
    width: root.inBox.w
    height: root.inBox.h
    renderStrategy: Canvas.Cooperative
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var f = root.flight
      if (!f) return
      var p = root.poseAt(f, root.clock)
      ctx.save()
      ctx.translate(-x, -y)
      Flight.paintTrail(ctx, f.plan.frames, p.i, f.plan.length)
      Flight.paintPlane(ctx, p.x, p.y, f.plan.length, p, f.plane.paper, 1)
      ctx.restore()
    }
  }

  // its shadow on the floor, and the dust when it touches down
  Canvas {
    id: floorCanvas
    visible: !!root.flight || root.puffAge >= 0
    width: Math.ceil((root.flight ? root.flight.plan.length : 150) * 5)
    height: Math.ceil((root.flight ? root.flight.plan.length : 150) * 1.2)
    y: Math.round(root.floorY - height * 0.8)
    renderStrategy: Canvas.Cooperative
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var f = root.flight
      ctx.save()
      ctx.translate(-x, -y)
      if (f) {
        var p = root.poseAt(f, root.clock)
        Flight.paintShadow(ctx, p.x, root.floorY, f.plan.length, p.h, 1)
      }
      if (root.puffAge >= 0) Flight.paintDust(ctx, root.puff, root.puffAge)
      ctx.restore()
    }
  }

  // the plane you just threw, on its way out
  Canvas {
    id: outCanvas
    visible: !!root.outgoing
    width: root.outgoing ? root.outgoing.box.w : 1
    height: root.outgoing ? root.outgoing.box.h : 1
    renderStrategy: Canvas.Cooperative
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var o = root.outgoing
      if (!o) return
      var of = o.plan.frames
      var j = Math.min(of.length - 1, Math.floor(root.outClock * o.plan.hz))
      ctx.save()
      ctx.translate(-x, -y)
      Flight.paintTrail(ctx, of, j, o.plan.length)
      Flight.paintPlane(ctx, of[j].x, of[j].y, o.plan.length, of[j], o.paper, 1)
      ctx.restore()
    }
  }
}
