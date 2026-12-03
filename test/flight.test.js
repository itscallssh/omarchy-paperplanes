// node test/flight.test.js — the flight's promises, checked without a shell.
const assert = require("assert")
const F = require("./run.js")("Flight.js", ["plan", "throwPath", "project", "hash32"])

const screens = [[1366, 768], [1920, 1080], [2560, 1440], [3840, 2160], [1280, 800]]
let n = 0
for (const [W, H] of screens) {
  for (let i = 0; i < 40; i++) {
    const seed = "plane-" + W + "-" + i
    const land = W * (0.14 + 0.72 * ((F.hash32(seed) % 1000) / 1000))
    const p = F.plan({ width: W, height: H, groundY: H - 3, landAt: land, seed })
    // it comes to rest close to where it was sent, on the floor, on screen
    assert(Math.abs(p.rest.x - land) < p.length * 0.8, `rest ${p.rest.x} far from ${land} (${seed})`)
    assert(Math.abs(p.rest.y - (H - 3 - p.length * 0.11)) < 1, "rests on the floor")
    assert(p.rest.x > p.length * 0.5 && p.rest.x < W - p.length * 0.5, "rests on screen")
    // it enters from off screen, high up, and never dips below the floor
    const first = p.frames[0]
    assert(first.x < 0 || first.x > W, "enters from a side")
    assert(first.y < H * 0.5, "enters high")
    for (const f of p.frames) {
      for (const k of ["x", "y", "pitch", "yaw", "roll", "depth"]) assert(Number.isFinite(f[k]), `${k} finite`)
      assert(f.y <= H - 3 - p.length * 0.11 + 0.5, "never under the floor")
    }
    // a visit takes a few seconds, not a blink and not forever
    assert(p.duration > 1.2 && p.duration < 9, `duration ${p.duration}`)
    // the last frames are still
    const a = p.frames[p.frames.length - 2], b = p.frames[p.frames.length - 1]
    assert(Math.abs(a.x - b.x) < 0.5, "comes to a stop")
    n++
  }
}
// the same plane flies the same way
const a = F.plan({ width: 1920, height: 1080, groundY: 1077, landAt: 900, seed: "same" })
const b = F.plan({ width: 1920, height: 1080, groundY: 1077, landAt: 900, seed: "same" })
assert.deepStrictEqual(a.frames.length, b.frames.length)
assert.deepStrictEqual(a.rest, b.rest)

// a throw leaves the screen
for (let i = 0; i < 20; i++) {
  const t = F.throwPath({ width: 1920, height: 1080, x: 960, y: 520, seed: "t" + i, dir: 1 })
  const last = t.frames[t.frames.length - 1]
  assert(last.x > 1920 || last.y < 0, "a thrown plane leaves")
  assert(t.duration < 3, "and soon")
}

// folding: the flat sheet faces you and is the shape of the page
const flat = F.project({ dir: 1, pitch: 0, yaw: 0, roll: 0 }, 100, 0, 0, 0)
let minX = 1e9, maxX = -1e9, minY = 1e9, maxY = -1e9
for (const f of flat) for (const [x, y] of f.pts) { minX = Math.min(minX, x); maxX = Math.max(maxX, x); minY = Math.min(minY, y); maxY = Math.max(maxY, y) }
assert(Math.abs((maxX - minX) - 72) < 1.5 && Math.abs((maxY - minY) - 100.8) < 1.5, `flat sheet ${maxX - minX} x ${maxY - minY}`)
console.log(`flight: all tests passed (${n} landings)`)
