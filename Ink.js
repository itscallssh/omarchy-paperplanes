.pragma library

// Rubber stamps you press at the foot of a letter: a word (important,
// thanks, secret), a kiss, a laugh, a flower, a heart.
//
// A real stamp never prints clean. The ink spreads a hair into the paper,
// one side of the rubber presses harder than the other, the fibres of the
// paper leave pale specks and streaks, and the ink lies thicker where it was
// pressed hardest. Each mark is drawn from a seed, so the same letter always
// shows the same impression, and the next press looks different.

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

// shape: what the rubber is cut as; ink: the pad it was pressed into.
var STAMPS = {
  important: { shape: "word", ink: "#c1272d", word: "stamp.important" },
  kiss: { shape: "lips", ink: "#cf1f4d" },
  haha: { shape: "laugh", ink: "#de6a12" },
  flower: { shape: "flower", ink: "#a8358a" },
  heart: { shape: "heart", ink: "#d42a3d" },
  thanks: { shape: "word", ink: "#24734a", word: "stamp.thanks" },
  secret: { shape: "word", ink: "#253f93", word: "stamp.secret" }
}
var ORDER = ["kiss", "haha", "flower", "heart", "important", "thanks", "secret"]

function valid(name) { return typeof name === "string" && STAMPS.hasOwnProperty(name) }
function isWord(name) { return valid(name) && STAMPS[name].shape === "word" }
function wordKey(name) { return isWord(name) ? STAMPS[name].word : "" }

function hexRgb(hex) {
  var n = parseInt(String(hex).slice(1), 16)
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}
function css(c, a) { return "rgba(" + Math.round(c[0]) + "," + Math.round(c[1]) + "," + Math.round(c[2]) + "," + (a === undefined ? 1 : a) + ")" }

// The ink as it sits on this paper: pale paper shows it true, kraft
// swallows some of it, and on night paper only a light pigment shows.
function inkOn(name, paper) {
  var c = hexRgb(valid(name) ? STAMPS[name].ink : "#c1272d")
  if (paper === "night") return [c[0] + (255 - c[0]) * 0.45, c[1] + (255 - c[1]) * 0.45, c[2] + (255 - c[2]) * 0.45]
  if (paper === "kraft") return [c[0] * 0.8, c[1] * 0.78, c[2] * 0.8]
  return c
}
// as "#rrggbb", which QML colors take too
function inkCss(name, paper) {
  var c = inkOn(name, paper)
  return "#" + c.map(function(v) { var h = Math.max(0, Math.min(255, Math.round(v))).toString(16); return h.length < 2 ? "0" + h : h }).join("")
}

// How far the stamp sits off square, in degrees.
function tilt(name, seed) {
  var r = rng(String(seed) + ":tilt")
  var k = isWord(name) ? 9 : 14
  return (r() * 2 - 1) * k
}

// The box a stamp of nominal size s needs, bleed included.
function box(name, s) {
  if (isWord(name)) return { w: Math.ceil(s * 1.75), h: Math.ceil(s * 0.85) }
  return { w: Math.ceil(s * 1.3), h: Math.ceil(s * 1.3) }
}

// ---------------------------------------------------------------- the rubber

function heartPath(ctx, k) {
  ctx.beginPath()
  ctx.moveTo(0, 0.36 * k)
  ctx.bezierCurveTo(-0.08 * k, 0.28 * k, -0.48 * k, 0.04 * k, -0.47 * k, -0.17 * k)
  ctx.bezierCurveTo(-0.46 * k, -0.4 * k, -0.17 * k, -0.47 * k, 0, -0.24 * k)
  ctx.bezierCurveTo(0.17 * k, -0.47 * k, 0.46 * k, -0.4 * k, 0.47 * k, -0.17 * k)
  ctx.bezierCurveTo(0.48 * k, 0.04 * k, 0.08 * k, 0.28 * k, 0, 0.36 * k)
  ctx.closePath()
}

function star(ctx, x, y, r) {
  ctx.beginPath()
  for (var i = 0; i < 10; i++) {
    var a = -Math.PI / 2 + i * Math.PI / 5, rr = i % 2 ? r * 0.45 : r
    if (i === 0) ctx.moveTo(x + Math.cos(a) * rr, y + Math.sin(a) * rr)
    else ctx.lineTo(x + Math.cos(a) * rr, y + Math.sin(a) * rr)
  }
  ctx.closePath(); ctx.fill()
}
function measureSpaced(ctx, word, space) {
  var w = 0
  for (var i = 0; i < word.length; i++) w += ctx.measureText(word[i]).width + (i < word.length - 1 ? space : 0)
  return w
}

// The cut of the rubber, in ink, centred on 0,0. Pale parts of the design
// are knocked out of the ink with "destination-out".
function rubber(ctx, shape, s, col, o) {
  var ink = css(col)
  ctx.fillStyle = ink
  ctx.strokeStyle = ink
  ctx.lineCap = "round"
  ctx.lineJoin = "round"
  function out(fn) { ctx.save(); ctx.globalCompositeOperation = "destination-out"; ctx.shadowColor = "transparent"; ctx.shadowBlur = 0; ctx.fillStyle = "rgba(0,0,0,1)"; ctx.strokeStyle = "rgba(0,0,0,1)"; fn(); ctx.restore() }

  if (shape === "word") {
    var w = s * 1.55, h = s * 0.62
    ctx.lineWidth = s * 0.05
    ctx.beginPath(); ctx.roundedRect(-w / 2, -h / 2, w, h, s * 0.07, s * 0.07); ctx.stroke()
    var m = s * 0.085
    ctx.lineWidth = s * 0.016
    ctx.beginPath(); ctx.roundedRect(-w / 2 + m, -h / 2 + m, w - 2 * m, h - 2 * m, s * 0.035, s * 0.035); ctx.stroke()
    var word = String(o.word || "").slice(0, 24)
    var latin = /^[\x20-\x7e]*$/.test(word)
    var family = o.family || "sans-serif"
    var px = Math.round(h * (latin ? 0.4 : 0.6))
    var space = latin ? px * 0.12 : 0
    ctx.textBaseline = "middle"
    ctx.textAlign = "left"
    // measured once: text width grows in step with its size
    var avail = w - 2 * m - s * 0.3
    ctx.font = "bold " + px + "px \"" + family + "\""
    var tw = latin ? measureSpaced(ctx, word, space) : ctx.measureText(word).width
    if (tw > avail && tw > 0) {
      px = Math.max(6, Math.floor(px * avail / tw))
      space = latin ? px * 0.12 : 0
      ctx.font = "bold " + px + "px \"" + family + "\""
      tw = latin ? measureSpaced(ctx, word, space) : ctx.measureText(word).width
    }
    var ty = latin ? 0 : h * 0.03
    if (latin) {
      var x = -tw / 2
      for (var i = 0; i < word.length; i++) {
        ctx.fillText(word[i], x, ty)
        x += ctx.measureText(word[i]).width + space
      }
    } else {
      ctx.textAlign = "center"
      ctx.fillText(word, 0, ty)
    }
    // the little stars rubber stamps put either side of the word
    var sx = w / 2 - m - s * 0.06
    star(ctx, -sx, 0, s * 0.032); star(ctx, sx, 0, s * 0.032)
    return
  }

  if (shape === "lips") {
    var lw = s * 1.0, lh = s * 0.6
    ctx.save()
    ctx.translate(0, -lh * 0.04)
    // upper lip, with its bow
    ctx.beginPath()
    ctx.moveTo(-lw / 2, lh * 0.02)
    ctx.bezierCurveTo(-lw * 0.36, -lh * 0.16, -lw * 0.2, -lh * 0.44, -lw * 0.1, -lh * 0.42)
    ctx.bezierCurveTo(-lw * 0.05, -lh * 0.41, -lw * 0.02, -lh * 0.32, 0, -lh * 0.29)
    ctx.bezierCurveTo(lw * 0.02, -lh * 0.32, lw * 0.05, -lh * 0.41, lw * 0.1, -lh * 0.42)
    ctx.bezierCurveTo(lw * 0.2, -lh * 0.44, lw * 0.36, -lh * 0.16, lw / 2, lh * 0.02)
    ctx.bezierCurveTo(lw * 0.3, lh * 0.0, lw * 0.12, -lh * 0.06, 0, lh * 0.0)
    ctx.bezierCurveTo(-lw * 0.12, -lh * 0.06, -lw * 0.3, lh * 0.0, -lw / 2, lh * 0.02)
    ctx.closePath(); ctx.fill()
    // lower lip, fuller
    ctx.beginPath()
    ctx.moveTo(-lw * 0.47, lh * 0.06)
    ctx.bezierCurveTo(-lw * 0.3, lh * 0.08, -lw * 0.12, lh * 0.1, 0, lh * 0.08)
    ctx.bezierCurveTo(lw * 0.12, lh * 0.1, lw * 0.3, lh * 0.08, lw * 0.47, lh * 0.06)
    ctx.bezierCurveTo(lw * 0.36, lh * 0.36, lw * 0.18, lh * 0.52, 0, lh * 0.52)
    ctx.bezierCurveTo(-lw * 0.18, lh * 0.52, -lw * 0.36, lh * 0.36, -lw * 0.47, lh * 0.06)
    ctx.closePath(); ctx.fill()
    // the lines in the lips, running across them like real lip prints
    var r = rng(String(o.seed) + ":lips")
    out(function() {
      for (var j = 0; j < 30; j++) {
        var u = (j + r() * 0.6) / 30 * 2 - 1
        var upper = j % 2 === 0
        var x0 = u * lw * 0.44
        var edge = upper ? -lh * (0.34 - 0.22 * Math.abs(u) * Math.abs(u)) : lh * (0.48 - 0.34 * u * u)
        var y0 = upper ? lh * 0.0 : lh * 0.1
        var len = (0.45 + r() * 0.5)
        ctx.lineWidth = Math.max(0.6, s * (0.006 + r() * 0.01))
        ctx.globalAlpha = 0.45 + r() * 0.45
        ctx.beginPath()
        ctx.moveTo(x0, y0)
        ctx.quadraticCurveTo(x0 + u * lw * 0.05, y0 + (edge - y0) * 0.5, x0 + u * lw * 0.08 + (r() - 0.5) * s * 0.03, y0 + (edge - y0) * len)
        ctx.stroke()
      }
      ctx.globalAlpha = 1
      // where the lips part
      ctx.lineWidth = s * 0.02
      ctx.beginPath()
      ctx.moveTo(-lw * 0.36, lh * 0.045)
      ctx.bezierCurveTo(-lw * 0.12, lh * 0.02, lw * 0.12, lh * 0.02, lw * 0.36, lh * 0.045)
      ctx.stroke()
    })
    ctx.restore()
    return
  }

  if (shape === "laugh") {
    var R = s * 0.5
    ctx.lineWidth = s * 0.05
    ctx.beginPath(); ctx.arc(0, 0, R - s * 0.025, 0, Math.PI * 2); ctx.stroke()
    ctx.lineWidth = s * 0.016
    ctx.beginPath(); ctx.arc(0, 0, R - s * 0.095, 0, Math.PI * 2); ctx.stroke()
    // eyes squeezed shut
    ctx.lineWidth = s * 0.05
    for (var e = -1; e <= 1; e += 2) {
      ctx.beginPath()
      ctx.moveTo(e * s * 0.22, -s * 0.07)
      ctx.quadraticCurveTo(e * s * 0.14, -s * 0.2, e * s * 0.06, -s * 0.07)
      ctx.stroke()
      // a happy tear
      ctx.beginPath()
      var tx = e * s * 0.25, ty2 = -s * 0.03
      ctx.moveTo(tx, ty2 - s * 0.05)
      ctx.quadraticCurveTo(tx + e * s * 0.045, ty2 + s * 0.01, tx, ty2 + s * 0.035)
      ctx.quadraticCurveTo(tx - e * s * 0.045, ty2 + s * 0.01, tx, ty2 - s * 0.05)
      ctx.fill()
    }
    // the open mouth
    ctx.beginPath()
    ctx.moveTo(-s * 0.23, s * 0.03)
    ctx.quadraticCurveTo(0, s * 0.07, s * 0.23, s * 0.03)
    ctx.bezierCurveTo(s * 0.2, s * 0.3, -s * 0.2, s * 0.3, -s * 0.23, s * 0.03)
    ctx.closePath(); ctx.fill()
    out(function() {
      // teeth
      ctx.beginPath()
      ctx.moveTo(-s * 0.19, s * 0.06)
      ctx.quadraticCurveTo(0, s * 0.095, s * 0.19, s * 0.06)
      ctx.lineTo(s * 0.175, s * 0.1)
      ctx.quadraticCurveTo(0, s * 0.135, -s * 0.175, s * 0.1)
      ctx.closePath(); ctx.fill()
      // the tongue, a paler patch
      ctx.globalAlpha = 0.45
      ctx.beginPath(); ctx.ellipse(-s * 0.09, s * 0.15, s * 0.18, s * 0.08); ctx.fill()
    })
    return
  }

  if (shape === "flower") {
    ctx.save()
    ctx.translate(0, -s * 0.1)
    // the stem and a leaf
    ctx.lineWidth = s * 0.035
    ctx.beginPath(); ctx.moveTo(0, s * 0.1); ctx.quadraticCurveTo(s * 0.05, s * 0.35, -s * 0.02, s * 0.58); ctx.stroke()
    ctx.save()
    ctx.translate(s * 0.03, s * 0.4); ctx.rotate(-0.7)
    ctx.beginPath(); ctx.ellipse(0, -s * 0.045, s * 0.2, s * 0.09); ctx.fill()
    ctx.restore()
    var n = 7
    for (var p = 0; p < n; p++) {
      ctx.save()
      ctx.rotate(p / n * Math.PI * 2 + 0.2)
      ctx.beginPath(); ctx.ellipse(s * 0.06, -s * 0.075, s * 0.3, s * 0.15); ctx.fill()
      ctx.restore()
    }
    out(function() {
      // veins and the gaps between petals
      for (var q = 0; q < n; q++) {
        ctx.save()
        ctx.rotate(q / n * Math.PI * 2 + 0.2)
        ctx.lineWidth = s * 0.012
        ctx.beginPath(); ctx.moveTo(s * 0.13, 0); ctx.lineTo(s * 0.3, 0); ctx.stroke()
        ctx.restore()
        ctx.save()
        ctx.rotate((q + 0.5) / n * Math.PI * 2 + 0.2)
        ctx.lineWidth = s * 0.02
        ctx.beginPath(); ctx.moveTo(s * 0.11, 0); ctx.lineTo(s * 0.37, 0); ctx.stroke()
        ctx.restore()
      }
      // the leaf's vein
      ctx.save()
      ctx.translate(s * 0.03, s * 0.4); ctx.rotate(-0.7)
      ctx.lineWidth = s * 0.01
      ctx.beginPath(); ctx.moveTo(s * 0.02, 0); ctx.lineTo(s * 0.17, 0); ctx.stroke()
      ctx.restore()
      ctx.beginPath(); ctx.arc(0, 0, s * 0.115, 0, Math.PI * 2); ctx.fill()
    })
    // the middle, dotted
    ctx.beginPath(); ctx.arc(0, 0, s * 0.085, 0, Math.PI * 2); ctx.fill()
    out(function() {
      var rr = rng("flower-seeds")
      for (var d = 0; d < 9; d++) {
        var a = d * 2.4, rad = s * 0.055 * Math.sqrt(d / 9)
        ctx.beginPath(); ctx.arc(Math.cos(a) * rad, Math.sin(a) * rad, s * (0.01 + rr() * 0.006), 0, Math.PI * 2); ctx.fill()
      }
    })
    ctx.restore()
    return
  }

  if (shape === "heart") {
    heartPath(ctx, s * 1.05); ctx.fill()
    out(function() {
      ctx.lineWidth = s * 0.025
      heartPath(ctx, s * 0.8); ctx.stroke()
      // a highlight cut into the rubber
      ctx.lineWidth = s * 0.035
      ctx.beginPath(); ctx.arc(-s * 0.2, -s * 0.13, s * 0.1, Math.PI * 1.05, Math.PI * 1.55); ctx.stroke()
    })
  }
}

// ---------------------------------------------------------------- the press

// Draws the impression of stamp `name`, nominal size s, centred on cx, cy.
// o: { seed, paper, word, family, clean }. clean draws the bare rubber,
// for the picker. The mark needs a canvas of its own, because the wear is
// cut out of what is already there.
function paint(ctx, cx, cy, s, name, o) {
  if (!valid(name)) return
  o = o || {}
  var shape = STAMPS[name].shape
  var col = inkOn(name, o.paper)
  ctx.save()
  ctx.translate(cx, cy)
  if (o.clean) { rubber(ctx, shape, s, col, o); ctx.restore(); return }

  var r = rng(String(o.seed) + ":" + name)
  var b = box(name, s)
  var hw = b.w / 2, hh = b.h / 2

  // the ink creeps a hair into the paper around the rubber
  ctx.save()
  ctx.globalAlpha = 0.28
  ctx.shadowColor = css(col, 0.9)
  ctx.shadowBlur = Math.max(1.5, s * 0.025)
  rubber(ctx, shape, s, col, o)
  ctx.restore()
  // the impression itself, with a second, fainter one where the hand rocked
  ctx.save()
  ctx.globalAlpha = 0.9
  rubber(ctx, shape, s, col, o)
  ctx.restore()
  if (r() < 0.55) {
    ctx.save()
    ctx.globalAlpha = 0.18
    ctx.translate((r() - 0.5) * s * 0.025, (r() - 0.5) * s * 0.025)
    rubber(ctx, shape, s, col, o)
    ctx.restore()
  }

  // wear: cut the paper's texture and the uneven pressure out of the ink
  ctx.save()
  ctx.globalCompositeOperation = "destination-out"
  var ang = r() * Math.PI * 2, ca = Math.cos(ang), sa = Math.sin(ang)
  var lean = 0.55 + r() * 0.45        // how unevenly it was pressed
  function light(x, y) { return Math.max(0, Math.min(1, 0.5 + 0.5 * (x * ca + y * sa) / (Math.max(hw, hh) * 0.9))) }

  // the side pressed lighter fades out
  var g = ctx.createLinearGradient(-ca * hw, -sa * hh, ca * hw, sa * hh)
  g.addColorStop(0, "rgba(0,0,0,0)")
  g.addColorStop(0.55, "rgba(0,0,0," + (0.08 * lean).toFixed(3) + ")")
  g.addColorStop(1, "rgba(0,0,0," + (0.5 * lean).toFixed(3) + ")")
  ctx.fillStyle = g
  ctx.fillRect(-hw, -hh, b.w, b.h)

  // patches the pad didn't reach
  for (var k = 0; k < 6; k++) {
    var px = (r() - 0.5) * b.w * 0.9, py = (r() - 0.5) * b.h * 0.9
    var pr = s * (0.06 + r() * 0.14)
    var pa = (0.12 + 0.4 * light(px, py)) * lean
    var rg = ctx.createRadialGradient(px, py, 0, px, py, pr)
    rg.addColorStop(0, "rgba(0,0,0," + pa.toFixed(3) + ")")
    rg.addColorStop(1, "rgba(0,0,0,0)")
    ctx.fillStyle = rg
    ctx.beginPath(); ctx.arc(px, py, pr, 0, Math.PI * 2); ctx.fill()
  }

  // the grain of the paper: specks of bare paper. Drawn as a handful of
  // paths, one per shade, rather than one by one: it looks the same and
  // costs a fraction.
  var shades = 6, dots = [], strokes = []
  for (var q = 0; q < shades; q++) { dots.push([]); strokes.push([]) }
  var specks = Math.round(b.w * b.h / 14)
  for (var i = 0; i < specks; i++) {
    var x = (r() - 0.5) * b.w, y = (r() - 0.5) * b.h
    var l = light(x, y)
    if (r() > 0.25 + 0.75 * l) continue
    var a = 0.25 + 0.75 * r() * (0.4 + 0.6 * l)
    var rad = 0.4 + 1.4 * r() * r() * Math.max(1, s / 110)
    dots[Math.min(shades - 1, Math.floor(a * shades))].push(x, y, rad)
  }
  for (var d = 0; d < shades; d++) {
    var ds = dots[d]
    if (!ds.length) continue
    ctx.fillStyle = "rgba(0,0,0," + ((d + 0.5) / shades).toFixed(3) + ")"
    ctx.beginPath()
    for (var j = 0; j < ds.length; j += 3) { ctx.moveTo(ds[j] + ds[j + 2], ds[j + 1]); ctx.arc(ds[j], ds[j + 1], ds[j + 2], 0, Math.PI * 2) }
    ctx.fill()
  }
  // and its fibres, short pale streaks mostly one way
  var fib = r() * Math.PI
  ctx.lineCap = "round"
  for (var f = 0; f < Math.round(s * 0.35); f++) {
    var fx = (r() - 0.5) * b.w, fy = (r() - 0.5) * b.h
    var fl = s * (0.02 + r() * 0.07), fa = fib + (r() - 0.5) * 0.5
    var fa2 = 0.25 + 0.45 * r() * light(fx, fy)
    r()   // (the old width draw, kept so every stamp keeps its look)
    strokes[Math.min(shades - 1, Math.floor(fa2 * shades))].push(fx, fy, fx + Math.cos(fa) * fl, fy + Math.sin(fa) * fl)
  }
  ctx.lineWidth = 0.9
  for (var e = 0; e < shades; e++) {
    var ss = strokes[e]
    if (!ss.length) continue
    ctx.strokeStyle = "rgba(0,0,0," + ((e + 0.5) / shades).toFixed(3) + ")"
    ctx.beginPath()
    for (var z = 0; z < ss.length; z += 4) { ctx.moveTo(ss[z], ss[z + 1]); ctx.lineTo(ss[z + 2], ss[z + 3]) }
    ctx.stroke()
  }
  ctx.restore()

  // where it was pressed hardest the ink lies thicker and darker
  ctx.save()
  ctx.globalCompositeOperation = "source-atop"
  var dk = ctx.createRadialGradient(-ca * hw * 0.6, -sa * hh * 0.6, 0, -ca * hw * 0.6, -sa * hh * 0.6, Math.max(hw, hh) * 1.3)
  dk.addColorStop(0, css([col[0] * 0.62, col[1] * 0.62, col[2] * 0.62], 0.35))
  dk.addColorStop(1, css([col[0] * 0.62, col[1] * 0.62, col[2] * 0.62], 0))
  ctx.fillStyle = dk
  ctx.fillRect(-hw, -hh, b.w, b.h)
  ctx.restore()

  ctx.restore()
}
