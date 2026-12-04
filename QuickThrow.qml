import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import "Flight.js" as Flight

// The quick throw. A strip of airmail paper drops in: type @name, a space,
// and what you want to say, then Enter. Names come up as you type, with
// their GitHub picture, and you can see straight away whether their computer
// has Paper Planes. Shift+Enter opens the full sheet instead.
Item {
  id: root

  property var service: null
  property bool active: false
  signal thrown(real x, real y, string paperName, string seed)
  signal expand(string to, string text)
  signal dismissed()

  readonly property var svc: service
  property alias field: input
  readonly property string paperName: svc ? svc.paper : "airmail"
  readonly property color ink: paperName === "night" ? "#ecebe6" : "#2b2b2b"
  // airmail blue, or a pale blue on night paper
  readonly property color accentInk: paperName === "night" ? "#9db4ff" : "#2c4a9a"

  // "@name message" → name, message, and whether the name is finished
  readonly property var parsed: {
    var t = input.text
    var m = /^@?([A-Za-z0-9-]{0,39})(\s+([\s\S]*))?$/.exec(t)
    if (!m) return { name: "", text: "", done: false, ok: false }
    return { name: m[1], text: m[3] || "", done: m[2] !== undefined, ok: true }
  }
  readonly property bool picking: active && parsed.ok && !parsed.done && parsed.name.length > 0 && !sending
  property int pick: 0
  property bool sending: false
  property real shown: 0
  property real launchT: 0
  property string seed: ""
  property bool shake: false

  readonly property var who: svc && parsed.done && svc.validName(parsed.name) ? svc.person(parsed.name) : null
  readonly property bool blocked: !!who && (who.state === "nouser" || who.state === "noplanes" || who.state === "old")

  onActiveChanged: {
    if (active) {
      sending = false; launchT = 0; pick = 0
      input.text = ""
      shown = 0; showIn.restart()
      if (svc) svc.suggest("")
      Qt.callLater(function() { input.forceActiveFocus() })
    } else {
      // the window stays mapped, so the strip has to take itself away
      showIn.stop()
      input.focus = false
      if (launchT >= 1) shown = 0
      else showOut.restart()
    }
  }
  // nothing is drawn while it's closed
  visible: active || shown > 0
  NumberAnimation { id: showOut; target: root; property: "shown"; to: 0; duration: Style.duration(160); easing.type: Easing.OutCubic }
  // the keyboard can arrive after the strip has opened
  readonly property bool windowActive: Window.active
  onWindowActiveChanged: if (windowActive && active) input.forceActiveFocus()
  // Esc closes it whatever has focus inside
  Keys.onEscapePressed: function(event) { root.dismissed(); event.accepted = true }

  NumberAnimation { id: showIn; target: root; property: "shown"; from: 0; to: 1; duration: Style.duration(260); easing.type: Easing.OutCubic }

  // worked out here rather than read from picking, which may not have caught up yet
  onParsedChanged: {
    if (!svc || !active) return
    var p = parsed
    if (p.ok && !p.done && p.name.length > 0) { svc.suggest(p.name); pick = 0 }
    if (p.done && svc.validName(p.name)) svc.lookup(p.name)
  }

  function complete(n) {
    input.text = "@" + n + " " + parsed.text
    input.cursorPosition = input.text.length
  }
  function go() {
    if (!svc || sending) return
    if (picking && svc.suggestions.length) { complete(svc.suggestions[Math.min(pick, svc.suggestions.length - 1)]); return }
    var n = parsed.name
    if (!svc.validName(n)) { nudge(); return }
    if (!parsed.text.trim()) { root.expand(n, ""); return }
    if (blocked) { nudge(); return }
    if (!svc.send(n, parsed.text, paperName)) { nudge(); return }
    seed = n + ":" + Date.now()
    sending = true
    // it goes at once; sealing and delivery carry on behind it
    launch.restart()
  }
  // belt and braces: the strip goes in under half a second, so one still
  // sending after 3 s has lost its animation and throws now
  Timer {
    interval: 3000
    running: root.sending && root.active
    onTriggered: { launch.stop(); launchT = 1; root.thrown(strip.x + strip.width * 0.82, strip.y + strip.height / 2, root.paperName, root.seed) }
  }
  function nudge() { shake = false; shake = true; shakeAnim.restart() }

  // the strip folds away to the right and the plane goes
  SequentialAnimation {
    id: launch
    NumberAnimation { target: root; property: "launchT"; from: 0; to: 1; duration: Style.duration(380); easing.type: Easing.InOutCubic }
    ScriptAction { script: root.thrown(strip.x + strip.width * 0.82, strip.y + strip.height / 2, root.paperName, root.seed) }
  }

  // a light veil, click outside to close
  Rectangle {
    anchors.fill: parent
    color: "black"
    opacity: 0.42 * root.shown * (1 - root.launchT)
    MouseArea { anchors.fill: parent; onClicked: root.dismissed() }
  }

  Item {
    id: strip
    width: Math.min(parent.width * 0.86, 680)
    height: 72
    x: (parent.width - width) / 2 + shakeX
    y: parent.height * 0.26 - (1 - root.shown) * 18
    opacity: root.shown * (1 - root.launchT)
    scale: 1 - 0.25 * root.launchT
    transformOrigin: Item.Right
    property real shakeX: 0
    SequentialAnimation {
      id: shakeAnim
      NumberAnimation { target: strip; property: "shakeX"; to: -8; duration: Style.duration(50) }
      NumberAnimation { target: strip; property: "shakeX"; to: 7; duration: Style.duration(70) }
      NumberAnimation { target: strip; property: "shakeX"; to: -4; duration: Style.duration(60) }
      NumberAnimation { target: strip; property: "shakeX"; to: 0; duration: Style.duration(60); easing.type: Easing.OutCubic }
    }

    Canvas {
      id: paper
      anchors.fill: parent
      anchors.margins: -14         // room for the shadow
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        Flight.paintSheet(ctx, 14, 14, strip.width, strip.height, root.paperName, "quick", 0, null)
      }
      onWidthChanged: requestPaint()
      Connections { target: root; function onPaperNameChanged() { paper.requestPaint() } }
    }
    MouseArea { anchors.fill: parent }

    // a little postmark-round badge with the plane in it
    Rectangle {
      id: glyph
      anchors.left: parent.left
      anchors.leftMargin: 20
      anchors.verticalCenter: parent.verticalCenter
      width: 38; height: 38; radius: 19
      color: Qt.rgba(root.accentInk.r, root.accentInk.g, root.accentInk.b, input.activeFocus ? 0.12 : 0.07)
      border.width: 1.5
      border.color: Qt.rgba(root.accentInk.r, root.accentInk.g, root.accentInk.b, 0.45)
      Text {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: 1
        textFormat: Text.PlainText
        text: "\u{F048A}"
        color: root.accentInk
        font.family: Style.font.family
        font.pixelSize: 19
        rotation: -18
      }
    }
    Rectangle {
      id: rule
      anchors.left: glyph.right
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      width: 1; height: 30
      color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.14)
    }
    TextInput {
      id: input
      anchors.left: rule.right
      anchors.leftMargin: 14
      anchors.right: parent.right
      anchors.rightMargin: 22
      anchors.verticalCenter: parent.verticalCenter
      clip: true
      readOnly: root.sending
      color: root.ink
      selectionColor: Qt.rgba(0.2, 0.4, 0.8, 0.35)
      font.family: Style.font.family
      font.pixelSize: Style.font.body + 5
      maximumLength: 1540
      Keys.onPressed: function(event) {
        var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
        if (enter && (event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) {
          root.expand(root.svc && root.svc.validName(root.parsed.name) ? root.parsed.name : "", root.parsed.text); event.accepted = true
        } else if (enter) { root.go(); event.accepted = true }
        else if (event.key === Qt.Key_Escape) { root.dismissed(); event.accepted = true }
        else if (event.key === Qt.Key_L && (event.modifiers & Qt.ControlModifier)) { root.svc.letters(root.svc.validName(root.parsed.name) ? root.parsed.name : ""); event.accepted = true }
        else if (event.key === Qt.Key_Tab && root.picking && root.svc.suggestions.length) { root.complete(root.svc.suggestions[root.pick]); event.accepted = true }
        else if (event.key === Qt.Key_Down && root.picking) { root.pick = Math.min(root.pick + 1, root.svc.suggestions.length - 1); event.accepted = true }
        else if (event.key === Qt.Key_Up && root.picking) { root.pick = Math.max(0, root.pick - 1); event.accepted = true }
      }
      // the placeholder: the name part in the airmail ink, the rest pale
      Row {
        visible: !input.text
        width: input.width
        clip: true
        spacing: 0
        Text {
          textFormat: Text.PlainText
          text: root.svc ? root.svc.strings.t("quick.hint.name") : ""
          color: Qt.rgba(root.accentInk.r, root.accentInk.g, root.accentInk.b, 0.7)
          font.family: input.font.family
          font.pixelSize: input.font.pixelSize
          font.bold: true
        }
        Text {
          textFormat: Text.PlainText
          text: root.svc ? root.svc.strings.t("quick.hint.rest") : ""
          color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.36)
          font.family: input.font.family
          font.pixelSize: input.font.pixelSize
        }
      }
    }
  }

  // names as you type
  Rectangle {
    id: list
    visible: root.picking && root.svc && root.svc.suggestions.length > 0
    x: strip.x + 52
    y: strip.y + strip.height + 8
    width: Math.min(320, strip.width - 60)
    height: col.height + 10
    radius: 10
    color: Commons.Color.popups.background
    border.width: 1
    border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.12)
    opacity: root.shown
    Column {
      id: col
      x: 5; y: 5
      width: parent.width - 10
      Repeater {
        model: root.svc ? root.svc.suggestions : []
        Rectangle {
          required property var modelData
          required property int index
          width: col.width
          height: 34
          radius: 7
          color: index === root.pick ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.22) : "transparent"
          Item {
            id: face
            x: 8; width: 22; height: 22
            anchors.verticalCenter: parent.verticalCenter
            Image { id: av; anchors.fill: parent; visible: false; asynchronous: true; cache: true; sourceSize: Qt.size(44, 44); source: "https://github.com/" + parent.parent.modelData + ".png?size=44" }
            Rectangle { id: mk; anchors.fill: parent; radius: 11; visible: false; layer.enabled: true }
            Rectangle { anchors.fill: parent; radius: 11; color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.1); visible: av.status !== Image.Ready }
            MultiEffect { anchors.fill: parent; source: av; visible: av.status === Image.Ready; maskEnabled: true; maskSource: mk }
          }
          Text {
            anchors.left: face.right; anchors.leftMargin: 10
            anchors.right: parent.right; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: "@" + parent.modelData
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: root.svc && root.svc.isKnown(parent.modelData)
          }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.complete(parent.modelData); input.forceActiveFocus() } }
        }
      }
    }
  }

  // who it's for, and whether they can catch it
  readonly property bool showError: !sending && !!svc && svc.sendState === "error"
  readonly property bool showWho: !showError && parsed.done && !picking && !!svc && svc.validName(parsed.name) && !!who
  Rectangle {
    visible: root.showWho || root.showError
    x: strip.x + 30
    y: strip.y + strip.height + 8
    width: strip.width - 60
    height: (root.showError ? errorText.implicitHeight : whoLine.implicitHeight) + 16
    radius: 10
    color: Commons.Color.popups.background
    border.width: 1
    border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.12)
    opacity: root.shown * (1 - root.launchT)
    WhoLine {
      id: whoLine
      visible: root.showWho
      x: 10; width: parent.width - 20
      anchors.verticalCenter: parent.verticalCenter
      svc: root.svc
      name: root.parsed.name
      ink: Commons.Color.popups.text
      buttonColor: Commons.Color.accent
      buttonText: Commons.Color.popups.background
    }
    Text {
      id: errorText
      visible: root.showError
      x: 12; width: parent.width - 24
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: !root.svc ? "" : root.svc.strings.t("error." + (root.svc.sendError || "failed").replace(/:.*/, ""))
              .split("%name").join(root.svc.lastSentTo).split("%tool").join(String(root.svc.sendError).replace(/^missing:/, ""))
      color: "#d0604f"
      font.family: Style.font.family
      font.pixelSize: Style.font.caption + 1
    }
  }

  // keys, and the shortcut, on a card of their own so they read over any window
  Rectangle {
    id: keys
    anchors.horizontalCenter: strip.horizontalCenter
    y: strip.y - height - 12
    width: keyRow.implicitWidth + 24
    height: keyRow.implicitHeight + 14
    radius: height / 2
    color: Qt.rgba(Commons.Color.popups.background.r, Commons.Color.popups.background.g, Commons.Color.popups.background.b, 0.94)
    border.width: 1
    border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.1)
    opacity: root.shown * (1 - root.launchT)
    Row {
      id: keyRow
      anchors.centerIn: parent
      spacing: 16
      Repeater {
        model: [["Enter", "key.throw"], ["Tab", "key.complete"], ["\u21E7 Enter", "key.full"], ["Ctrl L", "key.letters"], ["Esc", "key.close"]]
        Row {
          required property var modelData
          spacing: 6
          anchors.verticalCenter: parent.verticalCenter
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            height: capText.implicitHeight + 4
            width: capText.implicitWidth + 10
            radius: 4
            color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.08)
            border.width: 1
            border.color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.22)
            Text {
              id: capText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: parent.parent.modelData[0]
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.caption - 1
              font.bold: true
            }
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.svc ? root.svc.strings.t(parent.modelData[1]) : ""
            color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.7)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }
      Rectangle {
        visible: !!root.svc && root.svc.bindState === "unbound"
        anchors.verticalCenter: parent.verticalCenter
        height: bindLabel.implicitHeight + 8
        width: bindLabel.implicitWidth + 16
        radius: height / 2
        color: bindMouse.containsMouse ? Commons.Color.accent : Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.85)
        Text { id: bindLabel; anchors.centerIn: parent; textFormat: Text.PlainText; text: root.svc ? root.svc.strings.t("quick.bind") : ""; color: Commons.Color.popups.background; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true }
        MouseArea { id: bindMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.svc.bindKey() }
      }
    }
  }
}
