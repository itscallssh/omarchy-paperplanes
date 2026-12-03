.pragma library

// How a paper plane flies, lands, and is drawn.
//
// The flight is a small glider simulation, not a canned curve: the plane
// trades height for speed and speed for height (the phugoid), so it swoops,
// floats and settles the way a thrown dart does. Then it touches the floor,
// maybe hops once, skids, turns a little, and comes to rest leaning on a
// wing tip. The whole path is worked out before it is shown, so a frame is
// only a lookup.
//
// Screen coordinates: x to the right, y down. Inside the model: x is the
// nose, y is up, z is across the wings.

// ---------------------------------------------------------------- random

function hash32(s) {
  var h = 2166136261 >>> 0
  s = String(s)
  for (var i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0 }
  return h >>> 0
}

function rng(seed) {
  var a = hash32(seed) || 1
  return function () {
    a = (a + 0x6D2B79F5) >>> 0
    var t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function clamp(v, a, b) { return v < a ? a : (v > b ? b : v) }
function mix(a, b, t) { return a + (b - a) * t }
function smooth(t) { t = clamp(t, 0, 1); return t * t * (3 - 2 * t) }

// ---------------------------------------------------------------- flight

var HZ = 60

// Plans the whole visit: in from one side, high, a glide that swoops and
// floats and flattens out, a touchdown, a skid, and the rest pose. W and H
// are the screen, groundY the floor, landAt where it should come to rest.
//
// The glide is a smooth descent with the phugoid laid over it: a thrown
// dart dips, trades its speed back into a little climb, dips again, and
// each swing is smaller than the last. Speed follows the slope, faster
// going down and slower at the top of each swing, so it reads as flying
// rather than sliding along a line.
function plan(o) {
  var W = o.width, H = o.height
  var s = clamp(H / 1080, 0.6, 2.2)
  var L = (o.size || 150) * s
  var r = rng(o.seed)
  var dir = o.landAt > W / 2 ? 1 : -1
  if (r() < 0.25) dir = -dir
  if (o.fromSide === "left") dir = 1
  if (o.fromSide === "right") dir = -1
  var floor = L * 0.11
  var restX = clamp(o.landAt, L, W - L)
  var y0 = H * (0.16 + 0.2 * r())
  var yt = o.groundY - floor
  // the skid after touchdown is about this long
  var skid = L * (1.1 + 0.6 * r())
  // it needs room to glide in: a spot close to one side is reached from
  // the other
  function entry(d) { return d > 0 ? -L * 0.9 : W + L * 0.9 }
  if (((restX - dir * skid) - entry(dir)) * dir < W * 0.3 && !o.fromSide) dir = -dir
  var x0 = entry(dir)
  var xt = restX - dir * skid
  if ((xt - x0) * dir < W * 0.3) xt = x0 + dir * W * 0.3
  var span = (xt - x0) * dir
  var drop = yt - y0

  var swings = 1.1 + 0.8 * r()
  var amp = drop * (0.16 + 0.1 * r())
  var phase = 0.15 * r()
  function at(u) {
    // a descent that is steep early and flattens toward the floor
    var base = 1 - Math.pow(1 - u, 1.75)
    var swing = amp * Math.sin(Math.PI * 2 * swings * (u + phase)) * Math.pow(1 - u, 1.35) * smooth(u * 5)
    return { x: x0 + dir * span * u, y: Math.min(yt, y0 + drop * base - swing) }
  }

  // walk the curve at a speed that follows its slope
  var dense = [], len = 0, prev = at(0)
  dense.push({ u: 0, s: 0, x: prev.x, y: prev.y })
  for (var i = 1; i <= 1200; i++) {
    var p = at(i / 1200)
    len += Math.hypot(p.x - prev.x, p.y - prev.y)
    dense.push({ u: i / 1200, s: len, x: p.x, y: p.y })
    prev = p
  }
  var vBase = (W * 0.3 + 100 * r()) * Math.max(0.8, s * 0.9)
  var frames = []
  var yawAmp = 0.2 + 0.16 * r(), yawF = 0.8 + 0.5 * r(), yawP = r() * 6.28
  var depAmp = 0.07 + 0.05 * r(), depP = r() * 6.28
  var dist = 0, t = 0, idx = 0, lastPitch = 0, lastYaw = 0
  var spd = vBase * 1.25
  while (idx < dense.length - 1) {
    while (idx < dense.length - 1 && dense[idx + 1].s < dist) idx++
    var A = dense[idx], B = dense[Math.min(dense.length - 1, idx + 1)]
    var k = B.s > A.s ? (dist - A.s) / (B.s - A.s) : 0
    var x = mix(A.x, B.x, k), y = mix(A.y, B.y, k)
    var dx = (B.x - A.x) * dir, dy = B.y - A.y
    var slope = Math.atan2(-dy, Math.max(0.0001, dx))        // up is positive
    // faster going down, slower climbing; settles to a slower float near the end
    var target = vBase * (1 - 0.55 * Math.sin(slope)) * mix(1.15, 0.7, A.u)
    spd += (target - spd) * 0.06
    var pitch = lastPitch + (slope * 0.95 - lastPitch) * 0.18
    lastPitch = pitch
    var yaw = yawAmp * Math.sin(yawF * t + yawP) * Math.min(1, t * 1.2) * (1 - A.u * 0.6)
    var roll = clamp(-(yaw - lastYaw) * HZ * 0.9, -0.55, 0.55) + 0.035 * Math.sin(t * 11 + yawP)
    lastYaw = yaw
    var fast = clamp((spd - vBase * 0.85) / (vBase * 0.6), 0, 1)
    frames.push({
      x: x, y: y, pitch: pitch, yaw: yaw, roll: roll,
      depth: 1 + depAmp * Math.sin(t * 0.9 + depP) * (1 - A.u),
      h: o.groundY - y, dir: dir, speed: spd,
      flex: Math.sin(t * 37 + yawP) * (0.25 + 0.75 * fast), blur: fast, vy: (B.y - A.y) * spd / Math.max(1, B.s - A.s)
    })
    dist += spd / HZ
    t += 1 / HZ
    if (t > 12) break
  }
  var touchIndex = frames.length
  var lastF = frames[frames.length - 1]
  var vy = lastF && frames.length > 2 ? (lastF.y - frames[frames.length - 3].y) * HZ / 2 : 0
  var land = ground({ x: lastF.x, v: spd, gamma: -Math.atan2(vy, spd) }, dir, s, L, r, floor, restX)
  var lp = lastF
  for (var j = 0; j < land.samples.length; j++) {
    var b = land.samples[j]
    frames.push({
      x: b.x, y: o.groundY - b.h,
      pitch: mix(lp.pitch, b.pitch, smooth(b.u * 4)),
      yaw: mix(lp.yaw, b.yaw, smooth(b.u)),
      roll: mix(lp.roll, b.roll, smooth(b.u * 1.3)),
      depth: mix(lp.depth, 1, smooth(b.u)),
      h: b.h, dir: dir, speed: b.speed
    })
  }
  // nudge the whole path, a little more each frame, so it stops right
  // where it should; spread over the flight it can't be seen
  var miss = restX - frames[frames.length - 1].x
  for (var m = 0; m < frames.length; m++) frames[m].x += miss * smooth(m / (frames.length - 1))
  var rest = frames[frames.length - 1]
  return { frames: frames, rest: rest, length: L, dir: dir, scale: s, hz: HZ, duration: frames.length / HZ, touchIndex: touchIndex }
}

// The touchdown, one small hop if it came in steep, and the skid. The
// friction is chosen so it stops at restX.
function ground(air, dir, s, L, r, floor, restX) {
  var out = []
  var vx = air.v * Math.cos(air.gamma) * 0.72
  var vy = air.v * Math.sin(air.gamma)          // negative: coming down
  var h = floor, x = air.x
  var g = 980 * s
  var hop = Math.abs(vy) > 90 * s
  var hv = hop ? Math.min(110 * s, -vy * 0.22) : 0
  var hopTime = hop ? 2 * hv / g : 0
  var hopDist = vx * Math.pow(0.6, hopTime / 2) * hopTime
  var want = Math.max(L * 0.3, (restX - x) * dir - hopDist)
  var decel = clamp(vx * vx / (2 * want), 0.25 * g, 2.6 * g)
  var spin = (r() - 0.5) * 1.1
  var leanSide = r() < 0.5 ? -1 : 1
  var restYaw = spin
  var restRoll = leanSide * (0.18 + 0.08 * r())
  var est = vx / decel + hopTime + 0.2
  var t = 0, dt = 1 / 240, k = 0
  while (t < 6) {
    if (h > floor || hv > 0) {
      hv -= g * dt
      h += hv * dt
      if (h <= floor) { h = floor; hv = 0 }
      vx *= Math.pow(0.6, dt)
    } else {
      vx = Math.max(0, vx - decel * dt)
    }
    x += dir * vx * dt
    t += dt
    k++
    var u = clamp(t / est, 0, 1)
    if (k % 4 === 0) {
      out.push({
        x: x, h: h, u: u, speed: vx,
        pitch: -0.05 + (h - floor) / (L * 2) * 0.35,
        yaw: restYaw * smooth(u),
        roll: restRoll * smooth((u - 0.2) / 0.8) + 0.035 * Math.sin(t * 16) * (1 - u)
      })
    }
    if (vx <= 0.5 && h <= floor && hv === 0) {
      // the last little settle onto a wing tip
      for (var z = 1; z <= 16; z++) {
        var w = z / 16
        out.push({ x: x, h: h, u: 1, speed: 0, pitch: -0.05, yaw: restYaw, roll: restRoll * (1 + 0.12 * Math.sin(w * Math.PI) * (1 - w)) })
      }
      break
    }
  }
  return { samples: out, restX: x }
}

// A throw: from where the folded sheet hangs to off the nearest side, with a
// little climb first.
function throwPath(o) {
  var W = o.width, H = o.height
  var s = clamp(H / 1080, 0.6, 2.2)
  var L = (o.size || 150) * s
  var dir = o.dir || (o.x > W / 2 ? 1 : -1)
  var frames = []
  var x = o.x, y = o.y
  var v = 60 * s, vy = 10 * s
  var r = rng(o.seed + ":throw")
  var ph = r() * 6.28
  var t = 0
  while (t < 4) {
    var dt = 1 / HZ
    // a short draw back, the flick of the wrist, then it sails up and away
    if (t < 0.1) { v -= 500 * s * dt; vy += 120 * s * dt }
    else if (t < 0.28) { v += 4200 * s * dt; vy -= 1500 * s * dt }
    else { v += 120 * s * dt; vy += 260 * s * dt }
    x += dir * v * dt
    y += vy * dt
    t += dt
    frames.push({ x: x, y: y, pitch: clamp(-Math.atan2(vy, Math.max(80 * s, v)), -0.5, 0.7), yaw: 0.2 * Math.sin(t * 2 + ph) * Math.min(1, t * 3), roll: 0.22 * Math.sin(t * 3 + ph) * Math.min(1, t * 3), depth: 1 - 0.25 * Math.min(1, t * 0.8), h: H, dir: dir, speed: v, flex: Math.sin(t * 40) * clamp(v / (900 * s), 0, 1), blur: clamp((v - 500 * s) / (900 * s), 0, 1), vy: vy })
    if (x < -L * 1.2 || x > W + L * 1.2 || y < -L) break
  }
  return { frames: frames, length: L, dir: dir, hz: HZ, duration: frames.length / HZ }
}

// ---------------------------------------------------------------- the model

// Each face carries where its corners sit on the flat sheet (sx along the
// nose, sz across) and where they sit in the folded dart. Folding is a blend
// between the two.
var SHEET_W = 0.5, SHEET_H = 0.7
var N = [0.52, 0, 0], C = [-0.48, 0.0, 0], TL = [-0.5, 0.07, -0.34], TR = [-0.5, 0.07, 0.34], K = [-0.46, -0.15, 0]
var FACES = [
  // left keel and the flap under the left wing
  { sheet: [[0.7, -0.5], [0.7, 0], [-0.7, -0.5]], plane: [K, N, TL], kind: "under" },
  { sheet: [[0.7, 0.5], [0.7, 0], [-0.7, 0.5]], plane: [K, N, TR], kind: "under" },
  { sheet: [[0.7, 0], [-0.7, 0], [-0.7, -0.25]], plane: [N, C, K], kind: "keel" },
  { sheet: [[0.7, 0], [-0.7, 0], [-0.7, 0.25]], plane: [N, C, K], kind: "keel" },
  // the wings
  { sheet: [[0.7, 0], [-0.7, -0.5], [-0.7, 0]], plane: [N, TL, C], kind: "wing" },
  { sheet: [[0.7, 0], [-0.7, 0.5], [-0.7, 0]], plane: [N, TR, C], kind: "wing" }
]

function rotX(p, a) { var c = Math.cos(a), s = Math.sin(a); return [p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c] }
function rotY(p, a) { var c = Math.cos(a), s = Math.sin(a); return [p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c] }
function rotZ(p, a) { var c = Math.cos(a), s = Math.sin(a); return [p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2]] }
function sub(a, b) { return [a[0] - b[0], a[1] - b[1], a[2] - b[2]] }
function cross(a, b) { return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]] }
function norm(a) { var l = Math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l] }

var LIGHT = norm([-0.3, 0.62, 0.75])
var CAM_TILT = 0.5      // we look down on it a little, so the wings show
var QUARTER = 0.35

function hexRgb(hex) {
  hex = String(hex || "#f3ead6").replace("#", "")
  if (hex.length === 3) hex = hex[0] + hex[0] + hex[1] + hex[1] + hex[2] + hex[2]
  if (hex.length === 8) hex = hex.slice(2)
  var n = parseInt(hex, 16)
  if (!isFinite(n)) n = 0xf3ead6
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}
function rgba(c, k, a) {
  return "rgba(" + Math.round(clamp(c[0] * k, 0, 255)) + "," + Math.round(clamp(c[1] * k, 0, 255)) + "," + Math.round(clamp(c[2] * k, 0, 255)) + "," + (a === undefined ? 1 : a) + ")"
}

// Where a pose puts each corner on screen. fold: 1 is the dart, 0 the flat
// sheet facing you.
function project(pose, L, cx, cy, fold, flex) {
  fold = fold === undefined ? 1 : fold
  var f = smooth(fold)
  var dir = pose.dir || 1
  // the flat sheet faces you with its nose up; the dart flies along dir,
  // turned a little so you see into its wings
  var pitch = mix(Math.PI / 2, pose.pitch || 0, f)
  var roll = mix(Math.PI / 2, pose.roll || 0, f)
  var heading = dir > 0 ? 0 : Math.PI
  var yaw = heading + mix(0, dir * ((pose.yaw || 0) + QUARTER), f)
  var faces = []
  for (var i = 0; i < FACES.length; i++) {
    var F = FACES[i]
    var pts = []
    for (var j = 0; j < 3; j++) {
      var sp = F.sheet[j]
      var flat = [sp[0] * 0.72, 0, sp[1] * 0.72]
      var pl = F.plane[j]
      var p = [mix(flat[0], pl[0], f), mix(flat[1], pl[1], f), mix(flat[2], pl[2], f)]
      // the wing tips flex a little in the air
      if (flex && Math.abs(pl[2]) > 0.3) p[1] += flex * 0.05 * f
      p = rotX(p, roll)
      p = rotZ(p, pitch)
      p = rotY(p, yaw)
      p = rotX(p, CAM_TILT * f)
      pts.push(p)
    }
    var n = norm(cross(sub(pts[1], pts[0]), sub(pts[2], pts[0])))
    var lit = Math.abs(n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2])
    var facing = n[2]
    var scr = []
    var zs = 0
    for (var q = 0; q < 3; q++) {
      var P = pts[q]
      var persp = 4.2 / (4.2 - P[2])
      scr.push([cx + P[0] * L * persp, cy - P[1] * L * persp])
      zs += P[2]
    }
    faces.push({ pts: scr, z: zs / 3, lit: lit, facing: facing, kind: F.kind, idx: i })
  }
  faces.sort(function (a, b) { return a.z - b.z })
  return faces
}

// Draws one plane. pose from plan()/throwPath(); fold blends to the flat
// sheet for folding and unfolding.
function paintPlane(ctx, cx, cy, L, pose, paper, fold, alpha) {
  var name = PAPERS[paper] ? paper : ""
  var col = hexRgb(name ? PAPERS[name] : paper)
  var ff = smooth(fold === undefined ? 1 : fold)
  var a0 = alpha === undefined ? 1 : alpha
  // fast, it leaves a faint after-image of itself, like the eye does
  var sp = pose.blur || 0
  if (sp > 0.05 && ff > 0.9) {
    for (var g = 2; g >= 1; g--) {
      var gp = { dir: pose.dir, pitch: pose.pitch, yaw: pose.yaw, roll: pose.roll, depth: pose.depth }
      paintPlaneOnce(ctx, cx - pose.dir * L * 0.09 * g * sp, cy + (pose.vy || 0) * 0.012 * g * sp, L, gp, col, name, 1, a0 * 0.13 * sp / g, true)
    }
  }
  paintPlaneOnce(ctx, cx, cy, L, pose, col, name, fold, a0, false)
}

function paintPlaneOnce(ctx, cx, cy, L, pose, col, name, fold, alpha, ghost) {
  var ff = smooth(fold === undefined ? 1 : fold)
  var faces = project(pose, L * (pose.depth || 1), cx, cy, fold, pose.flex || 0)
  ctx.save()
  ctx.globalAlpha = alpha
  ctx.lineJoin = "round"
  ctx.lineCap = "round"
  for (var i = 0; i < faces.length; i++) {
    var F = faces[i]
    var k = 0.64 + 0.38 * F.lit
    if (F.kind === "under") k *= mix(1, 0.82, ff)
    if (F.kind === "keel") k *= mix(1, 0.78, ff)
    // a sheet held flat toward you is lit evenly, like paper on a desk
    k = mix(1.0, k, Math.min(1, ff * 1.6))
    var p = F.pts
    ctx.beginPath()
    ctx.moveTo(p[0][0], p[0][1]); ctx.lineTo(p[1][0], p[1][1]); ctx.lineTo(p[2][0], p[2][1]); ctx.closePath()
    if (ghost) { ctx.fillStyle = rgba(col, k); ctx.fill(); continue }
    // light runs along the face: brightest at the nose, a little shade where
    // the paper turns into the fold
    var mid = [(p[1][0] + p[2][0]) / 2, (p[1][1] + p[2][1]) / 2]
    var gx = ctx.createLinearGradient(p[0][0], p[0][1], mid[0], mid[1])
    gx.addColorStop(0, rgba(col, k * 1.06))
    gx.addColorStop(0.55, rgba(col, k * 0.99))
    gx.addColorStop(1, rgba(col, k * 0.9))
    ctx.fillStyle = gx
    ctx.fill()
    if (F.kind === "wing" && ff > 0.3) {
      // shade near the spine, where the wing folds down into the keel
      var spine = p[2], tip = p[1]
      var ao = ctx.createLinearGradient(spine[0], spine[1], tip[0], tip[1])
      ao.addColorStop(0, "rgba(0,0,0," + (0.13 * ff).toFixed(3) + ")")
      ao.addColorStop(0.35, "rgba(0,0,0,0)")
      ctx.fillStyle = ao
      ctx.fill()
    }
    ctx.strokeStyle = rgba(col, 0.52, 0.5 + 0.1 * ff)
    ctx.lineWidth = Math.max(0.6, L / 190)
    ctx.stroke()
    if (F.kind === "wing" && ff > 0.5) {
      var e = (ff - 0.5) * 2
      // the second fold on each wing, a soft valley from the nose
      var q = [mix(p[2][0], p[1][0], 0.42), mix(p[2][1], p[1][1], 0.42)]
      ctx.strokeStyle = "rgba(0,0,0," + (0.12 * e).toFixed(3) + ")"
      ctx.lineWidth = Math.max(0.6, L / 160)
      ctx.beginPath(); ctx.moveTo(p[0][0], p[0][1]); ctx.lineTo(q[0], q[1]); ctx.stroke()
      ctx.strokeStyle = "rgba(255,255,255," + (0.22 * e).toFixed(3) + ")"
      ctx.beginPath(); ctx.moveTo(p[0][0] + 0.8, p[0][1] - 0.8); ctx.lineTo(q[0] + 0.8, q[1] - 0.8); ctx.stroke()
      // the folded leading edge catches the light
      ctx.strokeStyle = "rgba(255,255,255," + ((0.2 + 0.3 * F.lit) * e).toFixed(3) + ")"
      ctx.lineWidth = Math.max(0.9, L / 100)
      ctx.beginPath(); ctx.moveTo(p[0][0], p[0][1]); ctx.lineTo(p[1][0], p[1][1]); ctx.stroke()
      if (name === "airmail") {
        // the airmail border shows along the trailing edge
        stripes(ctx, p[1], p[2], Math.max(1.6, L / 55), Math.max(3, L / 28), e)
      }
    }
  }
  ctx.restore()
}

// Red and blue airmail dashes along a line.
function stripes(ctx, a, b, w, dash, alpha) {
  var len = Math.hypot(b[0] - a[0], b[1] - a[1])
  if (len < 1) return
  var n = Math.max(2, Math.floor(len / dash))
  ctx.lineWidth = w
  ctx.lineCap = "butt"
  for (var i = 0; i < n; i++) {
    var t0 = i / n, t1 = (i + 0.62) / n
    ctx.strokeStyle = i % 2 ? "rgba(36,72,150," + (0.85 * alpha).toFixed(3) + ")" : "rgba(196,46,46," + (0.85 * alpha).toFixed(3) + ")"
    ctx.beginPath()
    ctx.moveTo(mix(a[0], b[0], t0), mix(a[1], b[1], t0))
    ctx.lineTo(mix(a[0], b[0], t1), mix(a[1], b[1], t1))
    ctx.stroke()
  }
  ctx.lineCap = "round"
}

// Creases on a flat sheet, for the note when it is unfolded.
function creases(w, h) {
  // the dart's folds as they would show on the opened sheet, in 0..1
  return [
    [[0.5, 0], [0.5, 1]],
    [[0.5, 0], [0, 0.36]], [[0.5, 0], [1, 0.36]],
    [[0.5, 0], [0.14, 1]], [[0.5, 0], [0.86, 1]],
    [[0.5, 0], [0.32, 1]], [[0.5, 0], [0.68, 1]]
  ]
}

// A soft shadow on the floor; stronger and smaller as the plane comes down.
function paintShadow(ctx, x, groundY, L, h, alpha) {
  var near = clamp(1 - h / (L * 6), 0, 1)
  var a = (0.06 + 0.26 * near * near) * (alpha === undefined ? 1 : alpha)
  if (a < 0.01) return
  var rx = L * (0.62 + 0.5 * (1 - near)), ry = Math.max(2, L * 0.07 * (0.6 + 0.6 * (1 - near)))
  ctx.save()
  ctx.translate(x, groundY - 1)
  ctx.scale(1, ry / rx)
  var g = ctx.createRadialGradient(0, 0, 0, 0, 0, rx)
  g.addColorStop(0, "rgba(0,0,0," + a.toFixed(3) + ")")
  g.addColorStop(0.55, "rgba(0,0,0," + (a * 0.45).toFixed(3) + ")")
  g.addColorStop(1, "rgba(0,0,0,0)")
  ctx.fillStyle = g
  ctx.beginPath(); ctx.arc(0, 0, rx, 0, Math.PI * 2); ctx.fill()
  ctx.restore()
}

// The faint wake behind a fast plane.
function paintTrail(ctx, frames, i, L) {
  var n = 26
  if (i < 3) return
  ctx.save()
  ctx.lineCap = "round"
  for (var k = Math.max(1, i - n); k < i; k++) {
    var a = frames[k - 1], b = frames[k]
    var age = (i - k) / n
    var sp = clamp((b.speed || 0) / (L * 3.4), 0, 1)
    var al = 0.16 * (1 - age) * sp
    if (al < 0.006) continue
    ctx.strokeStyle = "rgba(255,255,255," + al.toFixed(3) + ")"
    ctx.lineWidth = Math.max(0.8, L * 0.02 * (1 - age))
    ctx.beginPath(); ctx.moveTo(a.x - a.dir * L * 0.42, a.y + L * 0.02); ctx.lineTo(b.x - b.dir * L * 0.42, b.y + L * 0.02); ctx.stroke()
  }
  ctx.restore()
}

// How big a box the resting plane needs, around its centre.
function restBox(L) { return { w: Math.ceil(L * 1.5), h: Math.ceil(L * 0.75) } }

// ---------------------------------------------------------------- the sheet

var PAPERS = {
  airmail: "#f3f5f9", cream: "#f4ecda", sky: "#dfeaf3", rose: "#f3e0de", mint: "#e1efe3", kraft: "#d8c29f", night: "#2c3142"
}
function paperColor(name) { return PAPERS[name] || PAPERS.airmail }
function inkFor(name) { return name === "night" ? "#e8e4da" : (name === "kraft" ? "#3a2c1c" : "#2e2a25") }

// A sheet of paper on the desktop: the shadow it casts, the light across
// it, its grain, a lifted corner, the airmail border if it is airmail
// paper, and, once it has flown, the creases the folds left in it. stamp
// ({ line, date }) adds a postage stamp and a postmark.
function paintSheet(ctx, x, y, w, h, paper, seed, creased, stamp) {
  var name = PAPERS[paper] ? paper : "airmail"
  var col = hexRgb(PAPERS[name])
  var r = rng("sheet:" + seed)
  var curl = Math.min(w, h) * 0.06          // the lifted bottom-right corner
  var dark = name === "night"

  function outline() {
    ctx.beginPath()
    ctx.moveTo(x, y)
    ctx.lineTo(x + w, y)
    ctx.lineTo(x + w, y + h - curl)
    ctx.quadraticCurveTo(x + w - curl * 0.15, y + h - curl * 0.15, x + w - curl, y + h)
    ctx.quadraticCurveTo(x + w * 0.5, y + h + h * 0.004, x, y + h)
    ctx.closePath()
  }

  ctx.save()
  // a wide soft shadow and a tight contact shadow
  ctx.shadowColor = "rgba(0,0,0,0.28)"
  ctx.shadowBlur = Math.max(14, w * 0.09)
  ctx.shadowOffsetY = Math.max(6, w * 0.03)
  ctx.fillStyle = rgba(col, 1)
  outline(); ctx.fill()
  ctx.shadowColor = "rgba(0,0,0,0.22)"
  ctx.shadowBlur = 3
  ctx.shadowOffsetY = 1
  outline(); ctx.fill()
  ctx.restore()

  ctx.save()
  outline(); ctx.clip()
  // light falls across it from the top left, and the middle sags a little
  var g = ctx.createLinearGradient(x, y, x + w * 0.8, y + h)
  g.addColorStop(0, "rgba(255,255,255," + (dark ? 0.05 : 0.22) + ")")
  g.addColorStop(0.55, "rgba(255,255,255,0)")
  g.addColorStop(1, "rgba(0,0,0," + (dark ? 0.18 : 0.07) + ")")
  ctx.fillStyle = g
  ctx.fillRect(x, y, w, h)
  var v = ctx.createRadialGradient(x + w * 0.45, y + h * 0.4, Math.min(w, h) * 0.2, x + w * 0.5, y + h * 0.5, Math.max(w, h) * 0.75)
  v.addColorStop(0, "rgba(0,0,0,0)")
  v.addColorStop(1, "rgba(0,0,0," + (dark ? 0.2 : 0.07) + ")")
  ctx.fillStyle = v
  ctx.fillRect(x, y, w, h)
  // grain: fibres and specks
  for (var i = 0; i < 240; i++) {
    var fx = x + r() * w, fy = y + r() * h, fl = 2 + r() * 8, fa = r() * Math.PI
    ctx.strokeStyle = r() < 0.5 ? "rgba(0,0,0,0.03)" : "rgba(255,255,255," + (dark ? 0.03 : 0.1) + ")"
    ctx.lineWidth = 0.6
    ctx.beginPath(); ctx.moveTo(fx, fy); ctx.lineTo(fx + Math.cos(fa) * fl, fy + Math.sin(fa) * fl); ctx.stroke()
  }
  for (var d = 0; d < 90; d++) {
    ctx.fillStyle = "rgba(0,0,0," + (0.03 + 0.04 * r()).toFixed(3) + ")"
    ctx.fillRect(x + r() * w, y + r() * h, 0.9, 0.9)
  }

  if (name === "airmail") {
    // the red and blue chevrons round the edge
    var bw = Math.max(5, Math.min(w, h * 0.72) * 0.022), step = bw * 2.6
    ctx.save()
    // the band between the edge and an inner rectangle (drawn the other way round)
    ctx.beginPath()
    ctx.moveTo(x, y); ctx.lineTo(x + w, y); ctx.lineTo(x + w, y + h); ctx.lineTo(x, y + h); ctx.closePath()
    ctx.moveTo(x + bw, y + bw); ctx.lineTo(x + bw, y + h - bw); ctx.lineTo(x + w - bw, y + h - bw); ctx.lineTo(x + w - bw, y + bw); ctx.closePath()
    ctx.clip()
    var k = 0
    for (var t = -h; t < w + h; t += step) {
      ctx.fillStyle = k++ % 2 ? "rgba(34,70,150,0.82)" : "rgba(200,44,44,0.82)"
      ctx.beginPath()
      ctx.moveTo(x + t, y); ctx.lineTo(x + t + step * 0.5, y); ctx.lineTo(x + t + step * 0.5 - h, y + h); ctx.lineTo(x + t - h, y + h)
      ctx.closePath(); ctx.fill()
    }
    ctx.restore()
  }

  if (creased > 0) {
    var cs = creases()
    for (var c = 0; c < cs.length; c++) {
      var a = cs[c][0], b = cs[c][1]
      var ax = x + a[0] * w, ay = y + a[1] * h, bx = x + b[0] * w, by = y + b[1] * h
      // the faces either side of a fold catch the light differently
      ctx.fillStyle = "rgba(0,0,0," + (0.022 * creased * (c % 2 ? 1 : 0.45)).toFixed(3) + ")"
      ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.lineTo(c % 2 ? x : x + w, by); ctx.closePath(); ctx.fill()
      // and a fold is a dark valley beside a bright ridge
      ctx.lineWidth = 1.3
      ctx.strokeStyle = "rgba(0,0,0," + (0.09 * creased).toFixed(3) + ")"
      ctx.beginPath(); ctx.moveTo(ax, ay); ctx.lineTo(bx, by); ctx.stroke()
      ctx.lineWidth = 1
      ctx.strokeStyle = "rgba(255,255,255," + ((dark ? 0.08 : 0.35) * creased).toFixed(3) + ")"
      ctx.beginPath(); ctx.moveTo(ax + 1.2, ay); ctx.lineTo(bx + 1.2, by); ctx.stroke()
    }
  }

  // the lifted corner shows its underside
  var cx0 = x + w, cy0 = y + h
  var under = ctx.createLinearGradient(cx0 - curl, cy0 - curl, cx0 - curl * 0.4, cy0 - curl * 0.4)
  under.addColorStop(0, rgba(col, 0.78))
  under.addColorStop(1, rgba(col, 0.95))
  ctx.restore()
  ctx.save()
  ctx.fillStyle = "rgba(0,0,0,0.14)"
  ctx.beginPath(); ctx.moveTo(cx0, cy0 - curl); ctx.quadraticCurveTo(cx0 - curl * 0.15, cy0 - curl * 0.15, cx0 - curl, cy0); ctx.lineTo(cx0 - curl * 0.6, cy0 - curl * 0.25); ctx.closePath(); ctx.fill()
  ctx.fillStyle = under
  ctx.beginPath()
  ctx.moveTo(cx0, cy0 - curl)
  ctx.quadraticCurveTo(cx0 - curl * 0.15, cy0 - curl * 0.15, cx0 - curl, cy0)
  ctx.quadraticCurveTo(cx0 - curl * 0.75, cy0 - curl * 0.55, cx0 - curl * 0.82, cy0 - curl * 0.82)
  ctx.quadraticCurveTo(cx0 - curl * 0.55, cy0 - curl * 0.75, cx0, cy0 - curl)
  ctx.closePath()
  ctx.fill()
  ctx.strokeStyle = "rgba(0,0,0,0.12)"; ctx.lineWidth = 0.8; ctx.stroke()
  ctx.restore()

  if (stamp) stamp.paper = PAPERS[name]
  if (stamp) paintStamp(ctx, x + w - w * 0.07 - w * 0.17, y + h * 0.05 + (name === "airmail" ? w * 0.02 : 0), w * 0.17, stamp, r)
}

// A postage stamp with a paper plane on it, and a postmark across it.
function paintStamp(ctx, x, y, s, stamp, r) {
  var h = s * 1.2
  ctx.save()
  ctx.translate(x + s / 2, y + h / 2)
  ctx.rotate((r() - 0.5) * 0.08)
  ctx.translate(-s / 2, -h / 2)
  // perforated edge
  ctx.shadowColor = "rgba(0,0,0,0.18)"; ctx.shadowBlur = 2; ctx.shadowOffsetY = 1
  ctx.fillStyle = "#fbfaf6"
  ctx.fillRect(0, 0, s, h)
  ctx.shadowColor = "transparent"
  // the perforations show the letter underneath
  var hole = Math.max(1.2, s * 0.035), gap = hole * 3.2
  ctx.fillStyle = stamp.paper || "#f3f5f9"
  for (var px = gap / 2; px < s; px += gap) {
    ctx.beginPath(); ctx.arc(px, 0, hole, 0, 6.29); ctx.fill()
    ctx.beginPath(); ctx.arc(px, h, hole, 0, 6.29); ctx.fill()
  }
  for (var py = gap / 2; py < h; py += gap) {
    ctx.beginPath(); ctx.arc(0, py, hole, 0, 6.29); ctx.fill()
    ctx.beginPath(); ctx.arc(s, py, hole, 0, 6.29); ctx.fill()
  }
  // the picture: a plane over a sky
  var m = s * 0.12
  var sky = ctx.createLinearGradient(0, m, 0, h - m)
  sky.addColorStop(0, "#3f6fb5"); sky.addColorStop(1, "#9cc0e6")
  ctx.fillStyle = sky
  ctx.fillRect(m, m, s - 2 * m, h - 2 * m)
  ctx.fillStyle = "rgba(255,255,255,0.85)"
  ctx.beginPath(); ctx.arc(m + (s - 2 * m) * 0.3, h * 0.66, s * 0.09, 0, 6.29); ctx.arc(m + (s - 2 * m) * 0.42, h * 0.62, s * 0.11, 0, 6.29); ctx.arc(m + (s - 2 * m) * 0.55, h * 0.67, s * 0.08, 0, 6.29); ctx.fill()
  var cxp = s * 0.55, cyp = h * 0.38, L = s * 0.5
  ctx.fillStyle = "#ffffff"
  ctx.beginPath(); ctx.moveTo(cxp + L * 0.5, cyp - L * 0.12); ctx.lineTo(cxp - L * 0.5, cyp - L * 0.05); ctx.lineTo(cxp - L * 0.2, cyp + L * 0.08); ctx.closePath(); ctx.fill()
  ctx.fillStyle = "#dbe6f3"
  ctx.beginPath(); ctx.moveTo(cxp + L * 0.5, cyp - L * 0.12); ctx.lineTo(cxp - L * 0.2, cyp + L * 0.08); ctx.lineTo(cxp - L * 0.3, cyp + L * 0.22); ctx.closePath(); ctx.fill()
  ctx.restore()

  // the postmark: two rings and a date, struck slightly off the stamp
  ctx.save()
  var pr = s * 0.42
  ctx.translate(x - s * 0.08, y + h * 0.62)
  ctx.rotate(-0.22)
  ctx.strokeStyle = "rgba(40,40,50,0.55)"
  ctx.fillStyle = "rgba(40,40,50,0.6)"
  ctx.lineWidth = Math.max(0.8, s * 0.025)
  ctx.beginPath(); ctx.arc(0, 0, pr, 0, 6.29); ctx.stroke()
  ctx.beginPath(); ctx.arc(0, 0, pr * 0.72, 0, 6.29); ctx.stroke()
  ctx.textAlign = "center"
  ctx.textBaseline = "middle"
  ctx.font = "bold " + Math.max(6, Math.round(s * 0.13)) + "px sans-serif"
  ctx.fillText(String(stamp.date || ""), 0, 0)
  ctx.font = Math.max(5, Math.round(s * 0.09)) + "px sans-serif"
  ctx.fillText(String(stamp.line || "PAPER PLANES").slice(0, 18), 0, -pr * 0.86)
  // wavy cancellation lines
  for (var wv = 0; wv < 3; wv++) {
    ctx.beginPath()
    for (var q = 0; q <= 20; q++) {
      var xx = pr * 1.05 + q * s * 0.06, yy = -pr * 0.4 + wv * pr * 0.4 + Math.sin(q * 0.9) * s * 0.03
      if (q === 0) ctx.moveTo(xx, yy); else ctx.lineTo(xx, yy)
    }
    ctx.stroke()
  }
  ctx.restore()
}

// A little puff of dust where it touches down.
function dust(seed, x, groundY, L, dir) {
  var r = rng(seed + ":dust")
  var out = []
  for (var i = 0; i < 16; i++) {
    var side = r() < 0.7 ? dir : -dir
    out.push({
      x: x + (r() - 0.5) * L * 0.4, y: groundY - 1,
      vx: side * (20 + 90 * r()) * (L / 150), vy: -(10 + 45 * r()) * (L / 150),
      r0: L * (0.02 + 0.03 * r()), grow: L * (0.12 + 0.1 * r()), life: 0.55 + 0.5 * r()
    })
  }
  return out
}
function paintDust(ctx, parts, age) {
  for (var i = 0; i < parts.length; i++) {
    var p = parts[i]
    var u = age / p.life
    if (u <= 0 || u >= 1) continue
    var e = 1 - Math.pow(1 - u, 2)
    var x = p.x + p.vx * p.life * e, y = p.y + p.vy * p.life * e
    var rr = p.r0 + p.grow * e
    var a = 0.32 * (1 - u) * (1 - u)
    var g = ctx.createRadialGradient(x, y, 0, x, y, rr)
    g.addColorStop(0, "rgba(235,232,225," + a.toFixed(3) + ")")
    g.addColorStop(1, "rgba(235,232,225,0)")
    ctx.fillStyle = g
    ctx.beginPath(); ctx.arc(x, y, rr, 0, 6.29); ctx.fill()
  }
}

function postmarkDate(ms) {
  var d = new Date(ms)
  var m = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"][d.getMonth()]
  return (d.getDate() < 10 ? "0" : "") + d.getDate() + " " + m + " " + d.getFullYear()
}
