// node test/ink.test.js
const load = require("./run.js")
const I = load("Ink.js", ["STAMPS", "ORDER", "valid", "isWord", "wordKey", "tilt", "box", "paint", "inkOn", "inkCss"])
const assert = require("assert")
assert.deepStrictEqual(I.ORDER.slice().sort(), Object.keys(I.STAMPS).sort())
assert(I.valid("kiss") && !I.valid("") && !I.valid("toString") && !I.valid("__proto__") && !I.valid(null))
assert.strictEqual(I.tilt("heart", "abc"), I.tilt("heart", "abc"))
for (const n of I.ORDER) {
  assert(Math.abs(I.tilt(n, n + "x")) <= 14)
  const b = I.box(n, 100); assert(b.w > 0 && b.h > 0)
  for (const c of I.inkOn(n, "night")) assert(c >= 0 && c <= 255)
  assert(/^#[0-9a-f]{6}$/.test(I.inkCss(n, "kraft")))
}
// paint runs against a recording context, clean and worn, on every paper
const calls = { n: 0 }
const ctx = new Proxy({}, { get(t, k) {
  if (k in t) return t[k]
  if (k === "measureText") return () => ({ width: 10 })
  if (k === "createLinearGradient" || k === "createRadialGradient") return () => ({ addColorStop() {} })
  return () => { calls.n++ }
}, set(t, k, v) { t[k] = v; return true } })
for (const n of I.ORDER) for (const paper of ["airmail", "night", "kraft"]) for (const clean of [true, false])
  I.paint(ctx, 0, 0, 100, n, { seed: "s", paper, word: I.isWord(n) ? "WORD" : "", clean })
I.paint(ctx, 0, 0, 100, "nope", {})
assert(calls.n > 1000)
console.log("ink: all tests passed")
