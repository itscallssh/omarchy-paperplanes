// A QML file that declares the same property or function twice on its root
// object doesn't load at all, and the whole plugin goes quiet with it.
const fs = require("fs"), path = require("path")
const dir = path.join(__dirname, "..")
let bad = 0
for (const f of fs.readdirSync(dir).filter(f => f.endsWith(".qml"))) {
  const seen = {}
  fs.readFileSync(path.join(dir, f), "utf8").split("\n").forEach((line, i) => {
    const m = /^  (?:readonly\s+|default\s+|required\s+)*(?:property\s+[\w<>.]+\s+(\w+)|function\s+(\w+)\s*\(|signal\s+(\w+))/.exec(line)
    if (!m) return
    const name = m[1] || m[2] || m[3]
    if (seen[name]) { console.log(`FAIL ${f}:${i + 1} "${name}" is already declared on line ${seen[name]}`); bad++ }
    else seen[name] = i + 1
  })
}
if (bad) process.exit(1)
console.log("qml: no duplicate names")
