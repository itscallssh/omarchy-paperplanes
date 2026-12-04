import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Flight.js" as Flight
import "Ink.js" as Ink

// Paper Planes. Write a note, fold it, throw it at someone's GitHub name, and
// it glides onto their desktop and lands at the foot of the screen, where it
// waits until they open it.
//
// This service keeps who you are, listens for planes meant for you, and owns
// the windows: one for planes in the air, one small one for each plane
// resting on the floor, one for the sheet you write on, and one for a note
// you have opened. All of them sit on the layer above your windows; only
// the paper itself takes the pointer.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property var settings: ({})

  function configure(nextSettings) { settings = nextSettings || ({}) }
  function setting(name, fallback) {
    var v = settings ? settings[name] : undefined
    return v === undefined || v === null || v === "" ? fallback : v
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  property alias strings: strings

  readonly property string helper: Qt.resolvedUrl("planes").toString().replace(/^file:\/\//, "")
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || ((Quickshell.env("HOME") || "") + "/.local/state")) + "/omarchy/paperplanes"
  readonly property string monitorName: String(setting("monitor", ""))
  readonly property bool sessionLocked: shell ? !!shell.sessionLocked : false
  readonly property bool reduceMotion: Style.duration(1000) === 0

  // ---------------------------------------------------------------- who you are

  // You are your GitHub name, proved by signing in to GitHub once with only
  // gist permission. The helper keeps the token; this side never sees it.
  property string user: ""
  property var friends: []          // the names you have thrown to, newest first
  property var pinned: []           // friends you added yourself, in the order you added them
  property string paper: "airmail"
  // checking | signedout | linked | offline | missing
  property string linkState: "checking"
  property string missingTool: ""
  property bool migrating: false     // set up with v1's SSH key; needs one sign-in
  property string signedOutReason: "" // revoked | noscope, when GitHub took it back
  // "" | starting | code | error
  property string loginState: ""
  property string loginCode: ""
  property string loginUrl: ""
  property string loginError: ""     // expired | denied | offline | ratelimited | noscope | app | failed
  property bool codeCopied: false
  property bool configLoaded: false

  function validName(n) { return /^[A-Za-z0-9]([A-Za-z0-9]|-[A-Za-z0-9]){0,38}$/.test(String(n || "")) }

  // where we stand with GitHub; also the one way to retry after offline
  function check() {
    if (statusProc.running || loginProc.running) return
    // once we know who you are, a re-check happens quietly (the listener keeps going)
    if (!validName(user)) linkState = "checking"
    statusProc.running = true
  }
  function login() {
    if (loginProc.running) return
    loginState = "starting"
    loginError = ""
    loginCode = ""
    codeCopied = false
    loginProc.running = true
  }
  // the one retry button: sign in again after a failed sign-in, check again otherwise
  function retry() {
    if (loginState === "error" || linkState === "signedout") login()
    else check()
  }
  // ---- tools Paper Planes needs and the computer lacks: put them in for you
  property var missingTools: []
  property bool installing: false
  readonly property var toolPackages: ({ "jq": "jq", "curl": "curl", "openssl": "openssl", "gzip": "gzip" })
  function installMissing() {
    var pk = []
    for (var i = 0; i < missingTools.length; i++) {
      var p = toolPackages[missingTools[i]]
      if (p && pk.indexOf(p) < 0) pk.push(p)
    }
    if (!pk.length || installProc.running) return
    // a terminal asks for the password; Omarchy's own installer when it is there
    installProc.command = ["bash", "-c",
      'if command -v omarchy-launch-floating-terminal-with-presentation >/dev/null && command -v omarchy-pkg-add >/dev/null; then ' +
      'exec omarchy-launch-floating-terminal-with-presentation "omarchy-pkg-add $*"; ' +
      'else exec setsid xdg-terminal-exec bash -c "sudo pacman -S --needed $*; echo; read -rsn1 -p Done"; fi', "_"].concat(pk)
    installProc.running = true
    installing = true
    installTries = 0
    installWatch.restart()
  }
  Process { id: installProc }
  // the terminal goes off on its own, so look again every few seconds until
  // the tools are there, for ten minutes at most
  property int installTries: 0
  Timer {
    id: installWatch
    interval: 3000
    repeat: true
    running: false
    onTriggered: {
      if (root.linkState !== "missing" || ++root.installTries > 200) { stop(); root.installing = false; return }
      root.check()
    }
  }
  function cancelLogin() {
    if (loginProc.running) loginProc.running = false
    loginState = ""
    loginCode = ""
  }
  function openLogin() { Qt.openUrlExternally(loginUrl || "https://github.com/login/device") }
  function copyCode() {
    if (!/^[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(loginCode)) return
    copyProc.command = ["wl-copy", "--", loginCode]
    copyProc.running = true
    codeCopied = true
  }
  // how this computer is signed in: "device" (Paper Planes' own gist-only
  // sign-in) or "gh" (the GitHub CLI's, borrowed)
  property string authVia: "device"
  readonly property string repoUrl: "https://github.com/itscallssh/omarchy-paperplanes"
  readonly property string safetyUrl: repoUrl + "#is-it-safe-check-it-yourself-in-two-minutes"
  // GitHub's page for this sign-in, with its Revoke button
  function openAccess() {
    Qt.openUrlExternally(authVia === "gh" ? "https://github.com/settings/applications"
                                          : "https://github.com/settings/connections/applications/Ov23liYpVGDBTsqfRTVw")
  }
  function openSafety() { Qt.openUrlExternally(safetyUrl) }
  function logout() {
    if (logoutProc.running) return
    cancelLogin()
    logoutProc.running = true
  }

  function rememberFriend(name) {
    var next = [name]
    for (var i = 0; i < friends.length && next.length < 12; i++)
      if (String(friends[i]).toLowerCase() !== name.toLowerCase()) next.push(friends[i])
    friends = next
    saveConfig()
  }

  // ---- friends you keep: they come first everywhere a name is picked
  function isFriend(n) {
    n = String(n || "").toLowerCase()
    for (var i = 0; i < pinned.length; i++) if (String(pinned[i]).toLowerCase() === n) return true
    return false
  }
  function addFriend(n) {
    n = String(n || "").trim().replace(/^@/, "")
    if (!validName(n) || isFriend(n) || n.toLowerCase() === String(user).toLowerCase()) return
    pinned = pinned.concat([n]).slice(-100)
    saveConfig()
  }
  function removeFriend(n) {
    n = String(n || "").toLowerCase()
    pinned = pinned.filter(function(f) { return String(f).toLowerCase() !== n })
    saveConfig()
  }

  FileView {
    id: configFile
    path: root.stateDir + "/config.json"
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: {
      var o = null
      try { o = JSON.parse(text()) } catch (e) { o = null }
      if (o && typeof o === "object") {
        if (Array.isArray(o.friends)) root.friends = o.friends.filter(root.validName).slice(0, 12)
        if (typeof o.paper === "string" && Flight.PAPERS[o.paper]) root.paper = o.paper
        if (Array.isArray(o.known)) root.known = o.known.filter(root.validName).slice(0, 200)
        if (Array.isArray(o.pinned)) root.pinned = o.pinned.filter(root.validName).slice(0, 100)
      }
      root.configLoaded = true
      root.check()
    }
    onLoadFailed: { root.configLoaded = true; root.check() }
  }
  // who you are lives with the helper (auth.json), not here
  function saveConfig() {
    configFile.setText(JSON.stringify({ friends: friends, paper: paper, known: known, pinned: pinned }, null, 2) + "\n")
  }

  Process {
    id: statusProc
    command: ["bash", root.helper, "status"]
    stdout: StdioCollector { id: statusOut }
    onExited: function(code) {
      var o = null
      try { o = JSON.parse(String(statusOut.text || "").trim().split("\n").pop()) } catch (e) { o = null }
      if (!o || typeof o !== "object") { root.linkState = "offline"; return }
      if (o.state === "missing") {
        var tools = String(o.tools || o.tool || "").split(" ").filter(function(x) { return /^[a-z-]{1,20}$/.test(x) })
        if (!tools.length) tools = ["jq"]
        root.missingTools = tools
        root.missingTool = tools.join(", ")
        root.linkState = "missing"
        return
      }
      root.installing = false
      if (o.state === "signedout") {
        root.user = ""
        root.migrating = o.legacy === true
        root.signedOutReason = o.reason === "revoked" || o.reason === "noscope" ? o.reason : ""
        root.linkState = "signedout"
        return
      }
      if ((o.state === "linked" || o.state === "offline") && root.validName(o.user)) {
        root.user = o.user
        if (o.via === "gh" || o.via === "device") root.authVia = o.via
        root.migrating = false
        root.signedOutReason = ""
        root.linkState = o.state
        return
      }
      root.linkState = "offline"
    }
  }

  Process {
    id: loginProc
    command: ["bash", root.helper, "login"]
    stdout: SplitParser {
      onRead: function(line) {
        if (!line || line.length > 4000) return
        var o = null
        try { o = JSON.parse(line) } catch (e) { return }
        if (!o || typeof o !== "object") return
        if (o.event === "code" && /^[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(String(o.code))) {
          root.loginCode = o.code
          root.loginUrl = /^https:\/\/github\.com\/[A-Za-z0-9\/._-]*$/.test(String(o.url)) ? o.url : "https://github.com/login/device"
          root.loginState = "code"
          // paste-ready the moment GitHub's page opens
          root.copyCode()
          root.openLogin()
        } else if (o.event === "done" && root.validName(o.user)) {
          root.user = o.user
          root.loginState = ""
          root.loginCode = ""
          root.migrating = false
          root.signedOutReason = ""
          root.linkState = "linked"
          root.saveConfig()
        } else if (o.event === "error") {
          var r = String(o.reason || "")
          if (/^missing:[a-z-]{1,20}$/.test(r)) { root.missingTool = r.slice(8); root.loginState = ""; root.linkState = "missing"; return }
          root.loginError = /^(expired|denied|offline|ratelimited|noscope|app)$/.test(r) ? r : "failed"
          root.loginState = "error"
        }
      }
    }
    onExited: function(code) {
      if (root.loginState === "starting" || root.loginState === "code") {
        // ended without a word: cancelled, or something broke
        if (code !== 0 && code !== 143 && code !== 15) { root.loginError = "failed"; root.loginState = "error" }
        else if (root.linkState !== "linked") root.loginState = ""
      }
    }
  }

  Process {
    id: logoutProc
    command: ["bash", root.helper, "logout"]
    onExited: function() {
      root.user = ""
      root.migrating = false
      root.signedOutReason = ""
      root.linkState = "signedout"
      root.quickOpen = false
      root.lettersOpen = false
    }
  }
  Process { id: copyProc }

  // ---------------------------------------------------------------- the desktop

  readonly property var targetScreen: {
    var all = Quickshell.screens
    if (!all || !all.length) return null
    for (var i = 0; i < all.length; i++) if (monitorName !== "" && all[i].name === monitorName) return all[i]
    return all[0]
  }
  readonly property int screenW: targetScreen ? targetScreen.width : 1920
  readonly property int screenH: targetScreen ? targetScreen.height : 1080
  readonly property real floorY: screenH - 3
  readonly property real planeScale: Math.max(0.6, Math.min(2.2, screenH / 1080))
  readonly property real planeLength: 150 * planeScale

  // Planes on the floor, oldest first: {id, from, ts, text, paper, x, pose, opened}
  property var resting: []
  property var arrivals: []
  property var flying: null          // {plane, plan}
  property int maxResting: 8

  FileView {
    id: inboxFile
    path: root.stateDir + "/inbox.json"
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: {
      var o = null
      try { o = JSON.parse(text()) } catch (e) { o = null }
      if (o && Array.isArray(o.resting)) root.resting = o.resting.map(root.sanePlane).filter(function(p) { return !!p }).slice(-root.maxResting)
      root.adoptResting()
    }
  }
  function saveInbox() {
    inboxFile.setText(JSON.stringify({ resting: resting.map(function(p) {
      return { id: p.id, from: p.from, ts: p.ts, text: p.text, paper: p.paper, stamp: p.stamp, x: p.x, pose: p.pose, opened: !!p.opened }
    }) }) + "\n")
  }
  function sanePlane(p) {
    if (!p || typeof p !== "object" || !validName(p.from) || !/^[0-9a-f]{8,64}$/.test(String(p.id))) return null
    var pose = p.pose && typeof p.pose === "object" ? p.pose : null
    function num(v, a, b, d) { v = Number(v); return isFinite(v) ? Math.max(a, Math.min(b, v)) : d }
    return {
      id: String(p.id), from: String(p.from), ts: num(p.ts, 0, 4e9, 0),
      text: String(p.text || "").slice(0, 1500),
      paper: Flight.PAPERS[p.paper] ? p.paper : "airmail",
      stamp: Ink.valid(p.stamp) ? p.stamp : "",
      x: num(p.x, 0, 100000, 400),
      pose: pose ? { pitch: num(pose.pitch, -1, 1, -0.05), yaw: num(pose.yaw, -2, 2, 0), roll: num(pose.roll, -1, 1, 0.2), dir: pose.dir < 0 ? -1 : 1, depth: 1 } : { pitch: -0.05, yaw: 0.3, roll: 0.2, dir: 1, depth: 1 },
      opened: p.opened === true,
      trust: ["first", "known", "new"].indexOf(p.trust) >= 0 ? p.trust : ""
    }
  }

  // Somewhere along the floor with room for it.
  function pickSpot(seed) {
    var r = Flight.rng(seed)
    var gap = planeLength * 1.45
    var best = screenW * 0.5, bestRoom = -1
    for (var i = 0; i < 24; i++) {
      var x = screenW * (0.14 + 0.72 * r())
      var room = 1e9
      for (var k = 0; k < resting.length; k++) room = Math.min(room, Math.abs(resting[k].x - x))
      if (room >= gap) return x
      if (room > bestRoom) { bestRoom = room; best = x }
    }
    return best
  }

  function arrive(note) {
    var p = sanePlane(note)
    if (!p) return
    for (var i = 0; i < resting.length; i++) if (resting[i].id === p.id) return
    remember({ id: p.id, dir: "in", who: p.from, ts: p.ts || Math.floor(Date.now() / 1000), text: p.text, paper: p.paper, stamp: p.stamp })
    arrivals = arrivals.concat([p])
    Qt.callLater(launchNext)
  }
  function launchNext() {
    if (flying || !arrivals.length || sessionLocked || !targetScreen) return
    var p = arrivals[0]
    arrivals = arrivals.slice(1)
    p.x = pickSpot(p.id)
    var plan = Flight.plan({ width: screenW, height: screenH, groundY: floorY, landAt: p.x, seed: p.id, size: 150 })
    p.x = plan.rest.x
    p.pose = { pitch: plan.rest.pitch, yaw: plan.rest.yaw, roll: plan.rest.roll, dir: plan.rest.dir, depth: 1 }
    notify(strings.t("notify.incoming.title").split("%1").join(p.from), (p.trust === "new" ? strings.t("notify.newKey") + "\n" : "") + excerpt(p.text), "incoming", p.id)
    if (reduceMotion) { land(p); return }
    flying = { plane: p, plan: plan }
  }
  function land(p) {
    acknowledge(p.from, p.id, "landed")
    var next = resting.concat([p])
    while (next.length > maxResting) next.shift()
    resting = next
    flying = null
    saveInbox()
    if (arrivals.length) gapTimer.restart()
  }
  Timer { id: gapTimer; interval: 1400; onTriggered: root.launchNext() }
  onSessionLockedChanged: if (!sessionLocked) Qt.callLater(launchNext)

  function letGo(id) {
    resting = resting.filter(function(p) { return p.id !== id })
    if (hoverNote && hoverNote.id === id) hoverNote = null
    if (openNote && openNote.id === id) openNote = null
    saveInbox()
  }
  function markOpened(id) {
    var changed = false
    var from = ""
    var next = resting.map(function(p) { if (p.id === id && !p.opened) { changed = true; p.opened = true; from = p.from } return p })
    if (changed) { resting = next; saveInbox(); acknowledge(from, id, "opened") }
  }

  // ---------------------------------------------------------------- listening

  property bool listening: false
  // offline still listens: the helper keeps trying, and the first answer puts us right
  onUserChanged: Qt.callLater(pump)
  readonly property bool shouldListen: (linkState === "linked" || linkState === "offline") && validName(user)
  onShouldListenChanged: listenProc.running = shouldListen

  Process {
    id: listenProc
    command: ["bash", root.helper, "listen", root.user]
    stdout: SplitParser {
      onRead: function(line) {
        if (!line || line.length > 20000) return
        var o = null
        try { o = JSON.parse(line) } catch (e) { return }
        if (!o || typeof o !== "object") return
        if (o.event === "listening") { root.listening = true; if (root.linkState === "offline") root.check(); return }
        if (o.event === "offline") { root.listening = false; return }
        if (root.validName(o.from) && o.event !== "pong") root.markKnown(o.from)
        if (o.event === "ack") { root.receipt(o); return }
        if (o.event === "pong") { root.gotPong(o); return }
        if (o.event === "plane") root.arrive(o)
      }
    }
    onExited: function() {
      root.listening = false
      if (root.shouldListen) relisten.restart()
    }
  }
  Timer { id: relisten; interval: 15000; onTriggered: if (root.shouldListen) listenProc.running = true }

  // ---------------------------------------------------------------- throwing

  property bool composerOpen: false
  property string composerTo: ""
  property string sendState: ""      // "", sending, sent, error
  property string sendError: ""
  property string lastSentTo: ""

  function compose(to) {
    quickOpen = false
    lettersOpen = false
    composerTo = validName(to) ? to : ""
    sendState = ""
    sendError = ""
    openNote = null
    composerOpen = true
    if (linkState === "offline") check()
  }
  function closeComposer() { composerOpen = false }
  function safeThrow(x, y, paperName, seed) {
    try { skyScene.throwFrom(x, y, paperName, seed) }
    catch (e) { console.warn("paperplanes: sky throw failed: " + e) }
  }

  // Planes you threw wait here until one of the two routes takes them. The
  // plane on screen has already gone; this is the post behind it. A plane
  // that can't get out right now is tried again on its own (sooner when the
  // connection comes back), for up to a day, and survives a restart.
  property var outQueue: []          // {to, text, paper, stamp, tries, due}
  property var sending: null         // the one being sent now
  FileView {
    id: outbox
    path: root.stateDir + "/outbox.json"
    atomicWrites: true
    blockWrites: true
    printErrors: false
  }
  FileView {
    id: queueFile
    path: root.stateDir + "/queue.json"
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: {
      var o = null
      try { o = JSON.parse(text()) } catch (e) { o = null }
      if (o && Array.isArray(o.queue)) root.outQueue = o.queue.filter(function(j) {
        return j && root.validName(j.to) && typeof j.text === "string" && j.text.trim() && Date.now() - Number(j.made || 0) < 86400000
      }).map(function(j) { return { to: j.to, text: String(j.text).slice(0, 1500), paper: Flight.PAPERS[j.paper] ? j.paper : "airmail", stamp: Ink.valid(j.stamp) ? j.stamp : "", tries: 0, due: 0, made: Number(j.made), lid: /^l[0-9a-f]{4,24}$/.test(String(j.lid)) ? j.lid : "" } }).slice(0, 50)
      Qt.callLater(root.pump)
    }
  }
  function saveQueue() {
    var all = sending ? [sending].concat(outQueue) : outQueue
    queueFile.setText(JSON.stringify({ queue: all.map(function(j) { return { to: j.to, text: j.text, paper: j.paper, stamp: j.stamp, made: j.made, lid: j.lid || "" } }) }) + "\n")
  }

  function send(to, text, paperName, stampName) {
    to = String(to || "").trim().replace(/^@/, "")
    if (!validName(to)) { sendState = "error"; sendError = "baduser"; return false }
    if (!String(text || "").trim()) { sendState = "error"; sendError = "empty"; return false }
    paper = Flight.PAPERS[paperName] ? paperName : "airmail"
    lastSentTo = to
    rememberFriend(to)
    var lid = "l" + Date.now().toString(16) + Math.floor(Math.random() * 65536).toString(16)
    outQueue = outQueue.concat([{ to: to, text: String(text).slice(0, 1500), paper: paper, stamp: Ink.valid(stampName) ? stampName : "", tries: 0, due: 0, made: Date.now(), lid: lid }])
    remember({ id: lid, dir: "out", who: to, ts: Math.floor(Date.now() / 1000), text: String(text).slice(0, 1500), paper: paper, stamp: Ink.valid(stampName) ? stampName : "", state: "waiting" })
    sendState = "sending"
    sendError = ""
    saveQueue()
    pump()
    return true
  }
  function pump() {
    if (sendProc.running || sending || !outQueue.length || !validName(user)) return
    var now = Date.now(), soonest = -1
    for (var i = 0; i < outQueue.length; i++) {
      if (outQueue[i].due <= now) {
        var j = outQueue[i]
        outQueue = outQueue.slice(0, i).concat(outQueue.slice(i + 1))
        sending = j
        outbox.setText(JSON.stringify({ text: j.text, paper: j.paper, stamp: j.stamp }))
        sendProc.command = ["bash", helper, "send", user, j.to, stateDir + "/outbox.json"]
        sendProc.running = true
        return
      }
      if (soonest < 0 || outQueue[i].due < soonest) soonest = outQueue[i].due
    }
    if (soonest > 0) { retryTimer.interval = Math.max(500, soonest - now); retryTimer.restart() }
  }
  Timer { id: retryTimer; onTriggered: root.pump() }
  // the connection came back: try what's waiting now
  onListeningChanged: if (listening && outQueue.length) {
    outQueue = outQueue.map(function(j) { j.due = 0; return j })
    pump()
  }
  readonly property var backoff: [4, 10, 20, 40, 60, 120, 300, 600]
  Process {
    id: sendProc
    stdout: StdioCollector { id: sendOut }
    stderr: StdioCollector { id: sendErr }
    onExited: function(code) {
      var j = root.sending
      root.sending = null
      outbox.setText("")
      if (!j) { Qt.callLater(root.pump); return }
      if (code === 0) {
        var m = /^sent ([0-9a-f]{8,64})/.exec(String(sendOut.text || "").trim())
        if (m) root.recordSent(m[1], j.to)
        root.historyState(j.lid, "flying", m ? m[1] : "")
        root.flash("sent")
      } else {
        var e = String(sendErr.text || "").trim().split("\n").pop()
        e = /^(old|noplanes|nouser|offline|ratelimited|baduser|nokey|sign|seal|badnote|missing:[a-z-]+)$/.test(e) ? e : "failed"
        if (e === "old" || e === "noplanes" || e === "nouser") root.setPerson(j.to, e)
        var again = (e === "offline" || e === "ratelimited" || e === "failed" || e === "seal" || e === "sign") && Date.now() - j.made < 86400000
        if (again) {
          var wait = root.backoff[Math.min(j.tries, root.backoff.length - 1)] * 1000
          j.tries++
          j.due = Date.now() + wait
          root.outQueue = root.outQueue.concat([j])
          // say so once, the first time it has to wait
          if (j.tries === 2) root.notify(root.strings.t("notify.waiting.title").split("%1").join(j.to), root.strings.t("notify.waiting.body"), "waiting")
        } else {
          root.historyState(j.lid, "failed", "")
          root.lastFailure = { to: j.to, text: j.text, paper: j.paper, stamp: j.stamp, why: e }
          root.notify(root.strings.t("notify.failed.title").split("%1").join(j.to), root.strings.t("error." + e.replace(/:.*/, "")).split("%name").join(j.to).split("%tool").join(e.replace(/^[a-z]+:?/, "")), "waiting")
        }
      }
      root.sendState = root.outQueue.length ? "sending" : ""
      root.saveQueue()
      Qt.callLater(root.pump)
    }
  }
  // the last plane that could not be delivered at all, to write again from
  property var lastFailure: null
  function retryFailure() {
    var f = lastFailure
    if (!f) return
    lastFailure = null
    compose(f.to)
    composer.prefill(f.text)
  }

  // ---------------------------------------------------------------- who's who

  // Names whose computers have talked to ours: they have Paper Planes.
  property var known: []
  function isKnown(n) {
    n = String(n || "").toLowerCase()
    for (var i = 0; i < known.length; i++) if (String(known[i]).toLowerCase() === n) return true
    return false
  }
  function markKnown(n) {
    if (!validName(n) || isKnown(n)) return
    known = [n].concat(known).slice(0, 200)
    saveConfig()
  }

  // What we know about a name you are typing:
  //   checking | online | installed | old | noplanes | nouser | offline | limited | you
  // installed and noplanes come from their card (a paperplanes.json gist);
  // online is their computer answering a sealed knock right now.
  property var people: ({})
  property int peopleRev: 0
  function person(n) { peopleRev; return people[String(n || "").toLowerCase()] || null }
  function setPerson(n, state, seen) {
    if (!validName(n)) return
    var next = {}
    for (var k in people) next[k] = people[k]
    next[String(n).toLowerCase()] = { state: state, at: Date.now(), seen: seen || 0 }
    people = next
    peopleRev++
  }
  property string lookingUp: ""
  property string pingRef: ""
  function lookup(n) {
    n = String(n || "").trim().replace(/^@/, "")
    if (!validName(n)) return
    if (n.toLowerCase() === String(user).toLowerCase()) { setPerson(n, "you"); return }
    var p = person(n)
    if (p && p.state !== "checking" && p.state !== "offline" && p.state !== "limited" && Date.now() - p.at < 90000) return
    if (p && p.state === "checking" && lookingUp.toLowerCase() === n.toLowerCase()) return
    lookingUp = n
    setPerson(n, "checking")
    if (whoProc.running) whoProc.running = false
    whoProc.name = n
    whoProc.command = ["bash", helper, "who", n]
    whoProc.running = true
  }
  Process {
    id: whoProc
    property string name: ""
    stdout: StdioCollector { id: whoOut }
    stderr: StdioCollector { id: whoErr }
    onExited: function(code) {
      var n = whoProc.name
      if (n !== root.lookingUp) return
      var out = String(whoOut.text || "").trim()
      if (code !== 0) { root.setPerson(n, String(whoErr.text || "").trim() === "ratelimited" ? "limited" : "offline"); return }
      if (out === "nouser" || out === "noplanes" || out === "old") { root.setPerson(n, out); return }
      var m = /^yes (\d{1,12})$/.exec(out)
      if (!m) { root.setPerson(n, "offline"); return }
      var seen = Number(m[1])
      root.markKnown(n)
      // they have it: knock and see whether their computer is on right now
      if (!root.listening || !root.validName(root.user)) { root.setPerson(n, "installed", seen); return }
      root.setPerson(n, "checking", seen)
      pingProc.name = n
      pingProc.seen = seen
      pingProc.command = ["bash", root.helper, "ping", root.user, n]
      pingProc.running = true
    }
  }
  Process {
    id: pingProc
    property string name: ""
    property real seen: 0
    stdout: StdioCollector { id: pingOut }
    onExited: function(code) {
      var m = /^pinged ([0-9a-f]{8,64})/.exec(String(pingOut.text || "").trim())
      if (code !== 0 || !m) { root.setPerson(pingProc.name, "installed", pingProc.seen); return }
      root.pingRef = m[1]
      pongWait.name = pingProc.name
      pongWait.seen = pingProc.seen
      pongWait.restart()
    }
  }
  Timer {
    id: pongWait
    property string name: ""
    property real seen: 0
    interval: 14000
    onTriggered: {
      var p = root.person(name)
      if (p && p.state === "checking") root.setPerson(name, "installed", seen)
    }
  }
  function gotPong(o) {
    if (!validName(o.from)) return
    markKnown(o.from)
    if (o.ref === pingRef) { pongWait.stop(); setPerson(o.from, "online") }
  }

  // names for what you've typed: friends first, then GitHub
  property var suggestions: []
  property string suggestFor: ""
  function suggest(prefix) {
    prefix = String(prefix || "").replace(/^@/, "")
    suggestFor = prefix
    var low = prefix.toLowerCase()
    var local = []
    var pool = pinned.concat(friends, known)
    for (var i = 0; i < pool.length && local.length < 6; i++) {
      var n = String(pool[i])
      if ((!low || n.toLowerCase().indexOf(low) === 0) && local.indexOf(n) < 0) local.push(n)
    }
    suggestions = local
    if (prefix.length >= 2 && /^[A-Za-z0-9-]+$/.test(prefix)) findDelay.restart()
  }
  Timer {
    id: findDelay
    interval: 350
    onTriggered: {
      if (findProc.running) findProc.running = false
      findProc.prefix = root.suggestFor
      findProc.command = ["bash", root.helper, "find", root.suggestFor]
      findProc.running = true
    }
  }
  Process {
    id: findProc
    property string prefix: ""
    stdout: StdioCollector { id: findOut }
    onExited: function(code) {
      if (prefix !== root.suggestFor) return
      var got = String(findOut.text || "").split("\n").filter(root.validName)
      var all = root.suggestions.slice()
      for (var i = 0; i < got.length && all.length < 6; i++) {
        var dup = false
        for (var j = 0; j < all.length; j++) if (all[j].toLowerCase() === got[i].toLowerCase()) dup = true
        if (!dup) all.push(got[i])
      }
      root.suggestions = all
    }
  }

  // for friends who don't have it yet
  readonly property string repoUrl: "https://github.com/itscallssh/omarchy-paperplanes"
  function inviteText(n) {
    var p = person(n)
    if (p && p.state === "old")
      return strings.t("invite.update").split("%1").join(user || "").split("%2").join("omarchy plugin update io.github.itscallssh.paperplanes --yes && omarchy restart shell")
    return strings.t("invite.text").split("%1").join(user || "").split("%2").join("omarchy plugin add " + repoUrl + " --enable")
  }
  function copyInvite(n) {
    copyProc.command = ["wl-copy", "--", inviteText(n)]
    copyProc.running = true
    flash("copied")
  }
  property string bindState: ""
  function bindKey() {
    if (bindProc.running) return
    bindProc.running = true
  }
  Process {
    id: bindProc
    command: ["bash", root.helper, "bind"]
    stdout: StdioCollector { id: bindOut }
    onExited: function(code) {
      var out = String(bindOut.text || "").trim()
      root.bindState = code === 0 && (out === "bound" || out === "unbound") ? out : "failed"
      bindProc.command = ["bash", root.helper, "bind"]
    }
  }
  function checkBind() {
    if (bindProc.running) return
    bindProc.command = ["bash", helper, "bind", "--check"]
    bindProc.running = true
  }

  // ---------------------------------------------------------------- quick throw

  property bool quickOpen: false
  function quick() {
    if (linkState !== "linked" && linkState !== "offline") { compose(""); return }
    sendState = ""
    sendError = ""
    lettersOpen = false
    quickOpen = true
    if (!bindState) checkBind()
  }
  function closeQuick() { quickOpen = false }


  // ---------------------------------------------------------------- letters

  // Every plane you threw and caught, kept on this computer only, so you can
  // read a conversation back: {id, dir: in | out, who, ts, text, paper, stamp,
  // state (out only): waiting | flying | landed | opened | failed}
  property var history: []
  property int historyRev: 0
  readonly property int maxHistory: 1000
  FileView {
    id: historyFile
    path: root.stateDir + "/history.json"
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: {
      var o = null
      try { o = JSON.parse(text()) } catch (e) { o = null }
      if (o && Array.isArray(o.letters)) {
        var seen = {}
        // anything that arrived before the file was read stays too
        root.history = o.letters.map(root.saneLetter).concat(root.history).filter(function(x) {
          if (!x || seen[x.id]) return false
          seen[x.id] = true
          return true
        }).slice(-root.maxHistory)
        root.historyRev++
      }
      root.historyLoaded = true
      root.adoptResting()
      root.saveHistory()
    }
    onLoadFailed: { root.historyLoaded = true; root.adoptResting(); if (root.history.length) root.saveHistory() }
  }
  property bool historyLoaded: false
  // planes already on the desk from before there was a history belong in it
  function adoptResting() {
    if (!historyLoaded) return
    for (var i = 0; i < resting.length; i++) {
      var p = resting[i]
      remember({ id: p.id, dir: "in", who: p.from, ts: p.ts, text: p.text, paper: p.paper, stamp: p.stamp })
    }
  }
  function saneLetter(x) {
    if (!x || typeof x !== "object" || !validName(x.who) || (x.dir !== "in" && x.dir !== "out")) return null
    if (!/^([0-9a-f]{8,64}|l[0-9a-f]{4,24})$/.test(String(x.id))) return null
    var ts = Number(x.ts)
    return {
      id: String(x.id), dir: x.dir, who: String(x.who),
      ts: isFinite(ts) ? Math.max(0, Math.min(4e9, Math.floor(ts))) : 0,
      text: String(x.text || "").slice(0, 1500),
      paper: Flight.PAPERS[x.paper] ? x.paper : "airmail",
      stamp: Ink.valid(x.stamp) ? x.stamp : "",
      state: x.dir === "out" && ["waiting", "flying", "landed", "opened", "failed"].indexOf(x.state) >= 0 ? x.state : ""
    }
  }
  function saveHistory() {
    // never write over the file before it has been read
    if (!historyLoaded) return
    historyFile.setText(JSON.stringify({ letters: history }) + "\n")
  }
  function remember(x) {
    x = saneLetter(x)
    if (!x) return
    for (var i = history.length - 1; i >= 0; i--) if (history[i].id === x.id) return
    var next = history.concat([x])
    if (next.length > maxHistory) next = next.slice(-maxHistory)
    history = next
    historyRev++
    saveHistory()
  }
  // a letter you threw moves on: it got its real id, landed, was opened, or failed
  function historyState(id, state, newId) {
    if (!id) return
    var rank = { waiting: 0, failed: 1, flying: 2, landed: 3, opened: 4 }
    var hit = false
    var next = history.map(function(x) {
      if (x.dir !== "out" || x.id !== id) return x
      if (rank[state] < rank[x.state] && state !== "failed") return x
      hit = true
      var y = {}
      for (var k in x) y[k] = x[k]
      y.state = state
      if (newId && /^[0-9a-f]{8,64}$/.test(newId)) y.id = newId
      return y
    })
    if (!hit) return
    history = next
    historyRev++
    saveHistory()
  }
  // one line per person you've written with, newest conversation first
  readonly property var threads: {
    historyRev
    var by = {}, order = []
    for (var i = history.length - 1; i >= 0; i--) {
      var x = history[i], k = x.who.toLowerCase()
      if (!by[k]) { by[k] = { name: x.who, last: x, count: 0, unread: 0 }; order.push(k) }
      by[k].count++
    }
    for (var r = 0; r < resting.length; r++) {
      var t = by[resting[r].from.toLowerCase()]
      if (t && !resting[r].opened) t.unread++
    }
    return order.map(function(k) { return by[k] })
  }
  function lettersWith(n) {
    historyRev
    n = String(n || "").toLowerCase()
    return history.filter(function(x) { return x.who.toLowerCase() === n })
  }
  // still resting on your desk, so it can be opened the proper way
  function onDesk(id) {
    for (var i = 0; i < resting.length; i++) if (resting[i].id === id) return true
    return false
  }
  function forgetThread(n) {
    n = String(n || "").toLowerCase()
    history = history.filter(function(x) { return x.who.toLowerCase() !== n })
    historyRev++
    saveHistory()
  }

  property bool lettersOpen: false
  property string lettersWho: ""
  function letters(n) {
    quickOpen = false
    composerOpen = false
    openNote = null
    lettersWho = validName(n) ? n : (threads.length ? threads[0].name : (pinned.length ? pinned[0] : ""))
    lettersOpen = true
  }
  function closeLetters() { lettersOpen = false }
  // a reply typed straight into the conversation
  function replyFromLetters(to, text, x, y) {
    if (!send(to, text, paper, "")) return false
    lettersOpen = false
    safeThrow(x, y, paper, to + ":" + Date.now())
    return true
  }

  // ---------------------------------------------------------------- receipts

  // planes you threw: {id, to, ts, state: flying | landed | opened}
  property var sent: []
  FileView {
    id: sentFile
    path: root.stateDir + "/sent.json"
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: {
      var o = null
      try { o = JSON.parse(text()) } catch (e) { o = null }
      if (o && Array.isArray(o.sent)) root.sent = o.sent.filter(function(x) {
        return x && /^[0-9a-f]{8,64}$/.test(String(x.id)) && root.validName(x.to) && ["flying", "landed", "opened"].indexOf(x.state) >= 0
      }).slice(-30)
    }
  }
  function recordSent(id, to) {
    sent = sent.concat([{ id: id, to: to, ts: Math.floor(Date.now() / 1000), state: "flying" }]).slice(-30)
    sentFile.setText(JSON.stringify({ sent: sent }) + "\n")
  }
  function receipt(o) {
    if (!o || !/^[0-9a-f]{8,64}$/.test(String(o.ref)) || !validName(o.from)) return
    var rank = { flying: 0, landed: 1, opened: 2 }
    var hit = null
    var next = sent.map(function(x) {
      if (x.id === o.ref && x.to.toLowerCase() === String(o.from).toLowerCase() && rank[o.state] > rank[x.state]) { hit = x; return { id: x.id, to: x.to, ts: x.ts, state: o.state } }
      return x
    })
    if (!hit) return
    sent = next
    sentFile.setText(JSON.stringify({ sent: sent }) + "\n")
    historyState(o.ref, o.state, "")
    if (o.state === "landed") notify(strings.t("notify.landed.title").split("%1").join(hit.to), strings.t("notify.landed.body"), "landed")
    else notify(strings.t("notify.opened.title").split("%1").join(hit.to), strings.t("notify.opened.body"), "opened")
    flash(o.state)
  }

  // receipts go out one at a time
  property var ackQueue: []
  function acknowledge(to, ref, state) {
    if (!validName(to) || !validName(user)) return
    ackQueue = ackQueue.concat([[to, ref, state]])
    pumpAcks()
  }
  function pumpAcks() {
    if (ackProc.running || !ackQueue.length) return
    var a = ackQueue[0]
    ackQueue = ackQueue.slice(1)
    ackProc.command = ["bash", helper, "ack", user, a[0], a[1], a[2]]
    ackProc.running = true
  }
  Process { id: ackProc; onExited: Qt.callLater(root.pumpAcks) }

  // ---------------------------------------------------------------- telling you

  function excerpt(t) {
    t = String(t || "").replace(/\s+/g, " ").trim()
    return t.length > 90 ? t.slice(0, 88) + "…" : t
  }
  // notifications may render markup, so nothing from a plane reaches them raw
  function plain(t) { return String(t || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") }
  property var noteQueue: []
  // kind is incoming | landed | opened | waiting: each has its own airmail
  // badge, and a plane that just arrived can be opened from the notification
  function iconFor(kind) { return String(Qt.resolvedUrl("assets/" + kind + ".svg")).replace(/^file:\/\//, "") }
  function notifyArgs(title, body, kind) {
    var a = ["notify-send", "--app-name=Paper Planes", "--icon=" + iconFor(kind),
             "--urgency=" + (kind === "incoming" ? "normal" : "low"),
             "--category=" + (kind === "incoming" ? "im.received" : kind === "waiting" ? "transfer.error" : "transfer.complete"),
             "--expire-time=" + (kind === "incoming" ? 12000 : 7000),
             "--hint=string:x-canonical-private-synchronous:paperplanes-" + kind]
    return a
  }
  function notify(title, body, kind, planeId) {
    kind = ["incoming", "landed", "opened", "waiting"].indexOf(kind) >= 0 ? kind : "incoming"
    var args = notifyArgs(plain(title), plain(body), kind)
    // the newest arrival gets an Open button; it waits on its own process so
    // the other notifications never queue behind it
    if (kind === "incoming" && planeId && /^[A-Za-z0-9_-]{1,64}$/.test(planeId)) {
      openNotifyProc.running = false
      openNotifyProc.planeId = planeId
      openNotifyProc.command = args.concat(["--action=open=" + plain(strings.t("notify.action.open")), "--wait", "--", plain(title), plain(body)])
      Qt.callLater(function () { openNotifyProc.running = true })
      return
    }
    noteQueue = noteQueue.concat([args.concat(["--", plain(title), plain(body)])])
    pumpNotes()
  }
  function pumpNotes() {
    if (notifyProc.running || !noteQueue.length) return
    notifyProc.command = noteQueue[0]
    noteQueue = noteQueue.slice(1)
    notifyProc.running = true
  }
  Process { id: notifyProc; onExited: Qt.callLater(root.pumpNotes) }
  Process {
    id: openNotifyProc
    property string planeId: ""
    stdout: SplitParser {
      onRead: function(line) { if (String(line).trim() === "open") root.read(openNotifyProc.planeId, false) }
    }
  }

  // What the bar shows, most important first.
  property string flashState: ""     // sent | landed | opened, for a few seconds
  function flash(what) { flashState = what; flashTimer.restart() }
  Timer { id: flashTimer; interval: 9000; onTriggered: root.flashState = "" }
  readonly property int unreadCount: {
    var n = 0
    for (var i = 0; i < resting.length; i++) if (!resting[i].opened) n++
    return n + arrivals.length + (flying ? 1 : 0)
  }
  readonly property int inFlightCount: {
    var n = 0, now = Date.now() / 1000
    for (var i = 0; i < sent.length; i++) if (sent[i].state === "flying" && now - sent[i].ts < 12 * 3600) n++
    return n
  }
  readonly property string barState: {
    if (linkState === "missing") return "broken"
    if (linkState === "checking" && !user) return "setup"
    if (linkState !== "linked" && linkState !== "offline") return "setup"
    if (flying) return "incoming"
    if (unreadCount > 0) return "unread"
    if (sendProc.running) return "sending"
    if (outQueue.length) return "queued"
    if (flashState) return flashState
    if (!listening) return "offline"
    if (inFlightCount > 0) return "waiting"
    return "ready"
  }

  // ---------------------------------------------------------------- reading

  property var openNote: null        // the plane being read
  property bool noteFromBar: false
  function read(id, fromBar) {
    for (var i = 0; i < resting.length; i++) if (resting[i].id === id) {
      composerOpen = false
      lettersOpen = false
      noteFromBar = !!fromBar
      openNote = resting[i]
      markOpened(id)
      return
    }
  }
  function closeNote() { openNote = null }
  // the helper drops their planes from now on, before they are even checked;
  // what is already on your desk from them goes too
  function block(name) {
    if (!validName(name)) return
    var n = String(name).toLowerCase()
    blockQueue = blockQueue.concat([n])
    pumpBlock()
    resting = resting.filter(function(p) { return p.from.toLowerCase() !== n || (openNote && openNote.id === p.id) })
    friends = friends.filter(function(f) { return String(f).toLowerCase() !== n })
    known = known.filter(function(f) { return String(f).toLowerCase() !== n })
    pinned = pinned.filter(function(f) { return String(f).toLowerCase() !== n })
    saveConfig()
    saveInbox()
  }
  property var blockQueue: []
  function pumpBlock() {
    if (blockProc.running || !blockQueue.length) return
    blockProc.command = ["bash", helper, "block", blockQueue[0]]
    blockQueue = blockQueue.slice(1)
    blockProc.running = true
  }
  Process { id: blockProc; onExited: Qt.callLater(root.pumpBlock) }
  property var hoverNote: null

  // ---------------------------------------------------------------- windows

  // planes in the air
  PanelWindow {
    id: skyWindow
    screen: root.targetScreen
    // every overlay stays mapped and simply passes clicks through while it
    // is idle: making a new full-screen surface on demand cost Hyprland and
    // the GPU a few seconds before the first frame showed
    visible: true
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-paperplanes-sky"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: noInput
    Region { id: noInput }

    Sky {
      id: skyScene
      anchors.fill: parent
      flight: root.flying
      floorY: root.floorY
      onLanded: function(plane) { root.land(plane) }
    }
  }

  // one small window for each plane on the floor
  Variants {
    model: root.resting

    PanelWindow {
      id: perchWindow
      required property var modelData
      readonly property var box: Flight.restBox(root.planeLength)
      screen: root.targetScreen
      visible: !root.sessionLocked && !(root.openNote && root.openNote.id === modelData.id)
      color: "transparent"
      implicitWidth: box.w
      implicitHeight: box.h
      anchors { bottom: true; left: true }
      margins { left: Math.max(0, Math.round(modelData.x - box.w / 2)); bottom: 0 }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "omarchy-paperplanes-perch"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      mask: Region { item: perch.hitArea }

      Perch {
        id: perch
        anchors.fill: parent
        plane: perchWindow.modelData
        length: root.planeLength
        floorOffset: root.screenH - root.floorY
        fromLabel: root.strings.t("perch.from").arg(perchWindow.modelData.from)
        onOpenRequested: root.read(perchWindow.modelData.id, false)
        onHovered: root.hoverNote = perchWindow.modelData
      }
    }
  }

  // the sheet you write on
  PanelWindow {
    id: composerWindow
    screen: root.targetScreen
    visible: true
    color: "transparent"
    // only while it's open: nothing else may keep it holding the screen
    mask: root.composerOpen ? composerFull : noInput
    Region { id: composerFull; item: composer }
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-paperplanes-compose"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.composerOpen && !composer.folding ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Composer {
      id: composer
      anchors.fill: parent
      service: root
      active: root.composerOpen
      // close first, so a failing throw can never leave the sheet holding the screen
      onThrown: function(x, y, paperName, seed) { root.composerOpen = false; root.safeThrow(x, y, paperName, seed) }
      onDismissed: root.composerOpen = false
    }
  }

  // the quick throw: @name and a line, then Enter
  PanelWindow {
    id: quickWindow
    screen: root.targetScreen
    visible: true
    color: "transparent"
    mask: root.quickOpen ? quickFull : noInput
    Region { id: quickFull; item: quickThrow }
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-paperplanes-quick"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.quickOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    QuickThrow {
      id: quickThrow
      anchors.fill: parent
      service: root
      active: root.quickOpen
      onThrown: function(x, y, paperName, seed) { root.quickOpen = false; root.safeThrow(x, y, paperName, seed) }
      onExpand: function(to, text) { root.quickOpen = false; root.compose(to); composer.prefill(text) }
      onDismissed: root.quickOpen = false
    }
  }

  // your letters, person by person
  PanelWindow {
    id: lettersWindow
    screen: root.targetScreen
    visible: true
    color: "transparent"
    mask: root.lettersOpen ? lettersFull : noInput
    Region { id: lettersFull; item: lettersView }
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-paperplanes-letters"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.lettersOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Letters {
      id: lettersView
      anchors.fill: parent
      service: root
      active: root.lettersOpen
      onDismissed: root.lettersOpen = false
    }
  }

  // a note you have opened
  PanelWindow {
    id: noteWindow
    screen: root.targetScreen
    visible: true
    color: "transparent"
    mask: root.openNote || noteView.shownPlane ? noteFull : noInput
    Region { id: noteFull; item: noteView }
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-paperplanes-note"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.openNote || noteView.shownPlane ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    NoteView {
      id: noteView
      anchors.fill: parent
      service: root
      plane: root.openNote
      preloadPlane: root.hoverNote || (root.resting.length ? root.resting[root.resting.length - 1] : null)
      length: root.planeLength
      floorY: root.floorY
      onReplyRequested: function(to) { root.closeNote(); root.compose(to) }
      onLetGo: function(id) { root.letGo(id) }
      onBlockRequested: function(from) { root.block(from) }
      onClosed: root.closeNote()
    }
  }

  Component.onCompleted: configFile.path = configFile.path
}
