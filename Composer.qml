import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Flight.js" as Flight
import "Ink.js" as Ink

// A sheet of paper in the middle of the screen. Write to someone by their
// GitHub name, pick the paper, and throw: the stamp gets one last firm
// press, the sheet folds itself into a dart and goes at once. Sealing and
// sending happen behind it; if the plane can't get out, the service keeps
// trying and says so in the bar and a notification.
Item {
  id: root

  property var service: null
  property bool active: false
  signal thrown(real x, real y, string paperName, string seed)
  signal dismissed()

  readonly property var svc: service
  // offline with a name still writes: the plane says so if it can't leave
  readonly property bool ready: !!svc && (svc.linkState === "linked" || (svc.linkState === "offline" && svc.validName(svc.user)))
  property string paperName: svc ? svc.paper : "airmail"
  // the rubber stamp pressed at the foot of the letter, if any
  property string stampName: ""
  property string stampSeed: ""
  readonly property real stampSize: Math.round(sheetW * 0.25)
  readonly property color ink: Flight.inkFor(paperName)
  readonly property color inkSoft: Qt.rgba(ink.r, ink.g, ink.b, 0.55)

  readonly property real sheetH: Math.round(Math.min(640, height * 0.64))
  readonly property real sheetW: Math.round(sheetH * 0.714)
  readonly property real sheetX: Math.round((width - sheetW) / 2)
  readonly property real sheetY: Math.round((height - sheetH) / 2 - height * 0.02)

  // 0: a flat sheet, 1: a folded dart
  property real fold: 0
  property real hover: 0
  property bool folding: false
  property string throwSeed: ""
  property real shown: 0

  onActiveChanged: {
    if (active) {
      fold = 0; folding = false; shown = 0; showIn.restart()
      toField.text = svc && svc.composerTo ? svc.composerTo : ""
      Qt.callLater(root.focusFirst)
    } else {
      // closed mid-fold (a shell toggle, the service): the letter is already
      // on its way, so let the dart go rather than leave it hanging
      if (folding) { launch(); return }
      // the window stays mapped, so the sheet has to take itself away
      showIn.stop()
      showOut.restart()
    }
  }
  // Closed, everything sits at opacity 0, which the renderer skips for free.
  // Nothing here ever toggles visible: a Canvas that turns visible paints
  // itself again (the airmail sheet, its grain and shadow, every stamp chip),
  // and on a real screen that froze the opening for a couple of seconds.
  NumberAnimation { id: showOut; target: root; property: "shown"; to: 0; duration: Style.duration(160); easing.type: Easing.OutCubic }
  function focusFirst() {
    if (!ready) setupPage.forceActiveFocus()
    else (toField.text ? body : toField).forceActiveFocus()
  }
  // the keyboard can arrive after the sheet has opened
  readonly property bool windowActive: Window.active
  onWindowActiveChanged: if (windowActive && active) Qt.callLater(focusFirst)
  // signed in while the sheet is open: straight on to writing
  onReadyChanged: if (active) Qt.callLater(focusFirst)
  NumberAnimation { id: showIn; target: root; property: "shown"; from: 0; to: 1; duration: Style.duration(300); easing.type: Easing.OutQuint }
  // the sheet rises into place as it fades in
  readonly property real rise: (1 - shown) * Math.round(height * 0.03)

  // the quick throw hands over what you'd typed
  function prefill(text) {
    body.text = String(text || "").slice(0, 1500)
    Qt.callLater(function() { (toField.text ? body : toField).forceActiveFocus(); body.cursorPosition = body.text.length })
  }
  readonly property string toName: toField.text.trim().replace(/^@/, "")
  readonly property var toInfo: svc && svc.validName(toName) ? svc.person(toName) : null
  readonly property bool toBlocked: !!toInfo && (toInfo.state === "nouser" || toInfo.state === "noplanes" || toInfo.state === "old")
  Timer {
    id: lookupDelay
    interval: 450
    onTriggered: if (root.svc && root.svc.validName(root.toName)) root.svc.lookup(root.toName)
  }

  // press a stamp; pressing the one already there lifts it off
  function pressStamp(name) {
    if (folding) return
    if (name === stampName || !Ink.valid(name)) { inkMark.lift(); return }
    stampName = name
    stampSeed = name + ":" + Date.now()
    inkMark.strike()
  }

  function doThrow() {
    if (!ready || folding || toBlocked) return
    var to = toField.text.trim().replace(/^@/, "")
    if (!svc.send(to, body.text, paperName, stampName)) return
    throwSeed = to + ":" + Date.now()
    folding = true
    // a stamp gets one last firm press, so you see it go with the letter
    if (stampName) inkMark.press()
    foldUp.restart()
  }

  SequentialAnimation {
    id: foldUp
    PauseAnimation { duration: root.stampName ? Style.duration(380) : 0 }
    NumberAnimation { target: root; property: "fold"; from: 0; to: 1; duration: Style.duration(820); easing.type: Easing.InOutCubic }
    PauseAnimation { duration: Style.duration(140) }
    ScriptAction { script: root.launch() }
  }
  // Hands the dart to the sky and puts the sheet away, whatever happens.
  // A sheet left folding keeps its window taking every click on the screen,
  // so this is the one way out of folding, and nothing is allowed to skip it.
  function launch() {
    if (!folding) return
    var seed = throwSeed, p = paperName, x = width / 2, y = root.planeY()
    foldUp.stop()
    showIn.stop(); showOut.stop()
    shown = 0
    folding = false
    fold = 0
    hover = 0
    stampName = ""
    body.text = ""
    try { root.thrown(x, y, p, seed) }
    catch (e) { console.warn("paperplanes: throw failed: " + e); root.dismissed() }
  }
  // belt and braces: the fold takes about 1.3 s, so a sheet still folding
  // after 4 s has lost its animation and goes now
  Timer {
    interval: 4000
    running: root.folding
    onTriggered: root.launch()
  }

  // where the folded dart hangs
  readonly property real planeL: svc ? svc.planeLength * 1.15 : 130
  function planeY() { return sheetY + sheetH * 0.5 + Math.sin(hover) * 4 }
  readonly property int throwDir: 1
  FrameAnimation {
    running: root.folding
    onTriggered: { root.hover += frameTime * 3; plane.requestPaint() }
  }
  onFoldChanged: plane.requestPaint()

  // the room dims a little behind the paper
  Rectangle {
    anchors.fill: parent
    color: "black"
    opacity: 0.32 * root.shown * (1 - root.fold * 0.8)
    MouseArea { anchors.fill: parent; onClicked: if (!root.folding) root.dismissed() }
  }

  // drawn once, at the size of the sheet and its shadow; showing it and
  // scaling it in are left to the graphics card
  readonly property int sheetPad: Math.ceil(sheetW * 0.12) + 12
  Canvas {
    id: sheet
    x: root.sheetX - root.sheetPad
    y: root.sheetY - root.sheetPad
    width: root.sheetW + root.sheetPad * 2
    height: root.sheetH + root.sheetPad * 2
    // it stays over the folding dart for a moment, so the airmail sheet
    // turns into the plane rather than swapping for it
    z: 1
    opacity: root.shown * Math.max(0, 1 - root.fold / 0.16)
    scale: 0.98 + 0.02 * root.shown
    transform: Translate { y: root.rise }
    renderStrategy: Canvas.Cooperative
    // painted once, and again only when the paper or the size changes
    onWidthChanged: Qt.callLater(requestPaint)
    onHeightChanged: Qt.callLater(requestPaint)
    onAvailableChanged: if (available) Qt.callLater(requestPaint)
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      if (width < 2 || height < 2) return
      Flight.paintSheet(ctx, root.sheetPad, root.sheetPad, root.sheetW, root.sheetH, root.paperName, "compose", 0)
    }
    Connections {
      target: root
      function onPaperNameChanged() { sheet.requestPaint() }
      function onSheetHChanged() { sheet.requestPaint() }
    }
  }

  // the sheet as it folds; the same model the flying plane is drawn from
  // a square around the sheet's middle is all the folding ever needs
  Canvas {
    id: plane
    width: Math.ceil(root.sheetH * 1.5)
    height: width
    x: Math.round(root.width / 2 - width / 2)
    y: Math.round(root.sheetY + root.sheetH / 2 - height / 2)
    visible: root.folding && root.fold >= 0.02
    renderStrategy: Canvas.Cooperative
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var flatL = root.sheetH / 1.008
      var L = flatL + (root.planeL - flatL) * Flight.smooth(root.fold)
      var cy = (root.sheetY + root.sheetH / 2) + (root.planeY() - (root.sheetY + root.sheetH / 2)) * root.fold
      var pose = { dir: 1, pitch: 0.08 + 0.04 * Math.sin(root.hover), yaw: 0.05 * Math.sin(root.hover * 0.7), roll: 0.06 * Math.sin(root.hover * 1.3), depth: 1 }
      Flight.paintPlane(ctx, root.width / 2 - x, cy - y, L, pose, root.paperName, root.fold)
    }
  }

  // ---------------------------------------------------------------- on the paper

  Item {
    id: page
    x: root.sheetX + root.sheetW * 0.09
    y: root.sheetY + root.sheetH * 0.07
    width: root.sheetW * 0.82
    height: root.sheetH * 0.86
    z: 2
    opacity: root.shown * Math.max(0, 1 - root.fold * 3.5)
    enabled: opacity > 0.5
    transform: Translate { y: root.rise }
    scale: sheet.scale * (1 - 0.12 * Math.min(1, root.fold * 3.5))

    // ---- writing
    Item {
      anchors.fill: parent
      visible: root.ready

      Row {
        id: toRow
        width: parent.width
        spacing: 6
        Text {
          textFormat: Text.PlainText
          text: root.svc ? root.svc.strings.t("compose.to") : "To"
          color: root.inkSoft
          font.family: Style.font.family
          font.pixelSize: Style.font.body + 2
          anchors.baseline: toField.baseline
        }
        Text {
          textFormat: Text.PlainText
          text: "@"
          color: root.ink
          font.family: Style.font.family
          font.pixelSize: Style.font.body + 6
          anchors.baseline: toField.baseline
        }
        TextInput {
          id: toField
          width: toRow.width - x
          color: root.ink
          selectionColor: Qt.rgba(0.2, 0.4, 0.8, 0.35)
          font.family: Style.font.family
          font.pixelSize: Style.font.body + 6
          font.bold: true
          maximumLength: 39
          validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9-]{0,39}/ }
          KeyNavigation.tab: body
          Keys.onReturnPressed: body.forceActiveFocus()
          onTextChanged: { if (root.svc) root.svc.suggest(text); lookupDelay.restart() }
          onActiveFocusChanged: if (!activeFocus && root.svc && root.svc.validName(root.toName)) root.svc.lookup(root.toName)
          Keys.onEscapePressed: root.dismissed()
          Text {
            visible: !toField.text
            textFormat: Text.PlainText
            text: root.svc ? root.svc.strings.t("compose.toHint") : ""
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.3)
            font: toField.font
          }
        }
      }
      Rectangle { id: rule; y: toRow.height + 6; width: toRow.width; height: 1; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.18) }

      Flow {
        id: chips
        y: rule.y + 10
        width: parent.width
        spacing: 6
        // friends when the name is empty, names that match while you type
        readonly property var names: !root.svc ? [] : (toField.activeFocus && toField.text ? root.svc.suggestions.filter(function(n) { return n.toLowerCase() !== toField.text.toLowerCase() }).slice(0, 5) : (toField.text ? [] : root.svc.friends.slice(0, 5)))
        visible: names.length > 0
        Repeater {
          model: chips.names
          Rectangle {
            required property var modelData
            radius: height / 2
            height: chipText.implicitHeight + 6
            width: chipText.implicitWidth + 14
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, toField.text.toLowerCase() === String(modelData).toLowerCase() ? 0.16 : 0.07)
            Text { id: chipText; anchors.centerIn: parent; textFormat: Text.PlainText; text: "@" + parent.modelData; color: root.ink; font.family: Style.font.family; font.pixelSize: Style.font.caption }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { toField.text = parent.modelData; body.forceActiveFocus() } }
          }
        }
      }

      WhoLine {
        id: whoLine
        y: (chips.visible ? chips.y + chips.height : rule.y) + 10
        width: toRow.width
        lines: 3
        svc: root.svc
        name: root.toName
        ink: root.ink
        visible: !chips.visible && !!root.toInfo
      }

      Flickable {
        id: bodyFlick
        y: (whoLine.visible ? whoLine.y + whoLine.height : (chips.visible ? chips.y + chips.height : rule.y)) + 16
        width: parent.width
        height: footer.y - y - 10 - (root.stampName ? inkMark.height * 0.62 : 0)
        contentHeight: body.paintedHeight + 8
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        TextEdit {
          id: body
          width: bodyFlick.width
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.Wrap
          color: root.ink
          selectionColor: Qt.rgba(0.2, 0.4, 0.8, 0.35)
          font.family: Style.font.family
          font.pixelSize: Style.font.body + 5
          onTextChanged: if (text.length > 1500) text = text.slice(0, 1500)
          onCursorRectangleChanged: {
            if (cursorRectangle.y < bodyFlick.contentY) bodyFlick.contentY = cursorRectangle.y
            else if (cursorRectangle.y + cursorRectangle.height > bodyFlick.contentY + bodyFlick.height) bodyFlick.contentY = cursorRectangle.y + cursorRectangle.height - bodyFlick.height
          }
          Keys.onPressed: function(event) {
            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) { root.doThrow(); event.accepted = true }
            else if (event.key === Qt.Key_Escape) { root.dismissed(); event.accepted = true }
          }
          Text {
            visible: !body.text
            textFormat: Text.PlainText
            text: root.svc ? root.svc.strings.t("compose.bodyHint") : ""
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.3)
            font: body.font
            width: body.width
            wrapMode: Text.Wrap
          }
        }
      }

      StampInk {
        id: inkMark
        name: root.stampName
        seed: root.stampSeed
        paperName: root.paperName
        size: root.stampSize
        word: root.svc && Ink.isWord(root.stampName) ? root.svc.strings.t(Ink.wordKey(root.stampName)) : ""
        interactive: true
        x: parent.width - width + root.sheetW * 0.03
        y: footer.y - height + root.stampSize * 0.02
        onClicked: root.pressStamp(root.stampName)
        onLifted: root.stampName = ""
      }

      Column {
        id: footer
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: 10
        // the controls step aside first; the letter and its stamp go with the paper
        opacity: root.folding ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

        Text {
          width: parent.width
          visible: root.svc && root.svc.sendState === "error"
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: root.svc ? root.svc.strings.t("error." + root.svc.sendError.replace(/:.*/, "")).split("%tool").join(root.svc.sendError.replace(/^[a-z]+:?/, "")).split("%name").join(toField.text) : ""
          color: "#b3261e"
          font.family: Style.font.family
          font.pixelSize: Style.font.caption + 1
        }

        Row {
          spacing: 6
          Repeater {
            model: ["airmail", "cream", "sky", "rose", "mint", "kraft", "night"]
            Rectangle {
              required property var modelData
              width: 18; height: 18; radius: 9
              color: Flight.paperColor(modelData)
              // airmail shows its border
              Rectangle { visible: parent.modelData === "airmail"; anchors.fill: parent; anchors.margins: 3; radius: width / 2; color: "transparent"; border.width: 2; border.color: "#c62c2c"
                Rectangle { anchors.fill: parent; anchors.margins: 2; radius: width / 2; color: "transparent"; border.width: 1.5; border.color: "#2446a0" } }
              border.width: root.paperName === modelData ? 2 : 1
              border.color: root.paperName === modelData ? root.ink : Qt.rgba(0, 0, 0, 0.2)
              scale: root.paperName === modelData ? 1.12 : 1
              Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
              MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.paperName = parent.modelData }
            }
          }
        }

        // the stamps on the desk
        Flow {
          width: parent.width
          spacing: 6
          Repeater {
            model: Ink.ORDER
            Rectangle {
              id: chip
              required property var modelData
              readonly property bool on: root.stampName === modelData
              readonly property bool word: Ink.isWord(modelData)
              height: 26
              width: word ? wordLabel.implicitWidth + 16 : 30
              radius: 6
              color: on ? Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12) : (chipMouse.containsMouse ? Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.06) : "transparent")
              border.width: 1
              border.color: on ? Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.45) : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.14)
              Behavior on color { ColorAnimation { duration: Style.duration(120) } }
              Text {
                id: wordLabel
                visible: chip.word
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.svc ? root.svc.strings.t(Ink.wordKey(chip.modelData)) : ""
                color: Ink.inkCss(chip.modelData, root.paperName)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.bold: true
                font.letterSpacing: 0.6
              }
              Canvas {
                id: chipIcon
                visible: !chip.word
                anchors.centerIn: parent
                width: 22; height: 22
                renderStrategy: Canvas.Cooperative
                onPaint: {
                  var ctx = getContext("2d")
                  ctx.clearRect(0, 0, width, height)
                  Ink.paint(ctx, width / 2, height / 2, 17, chip.modelData, { paper: root.paperName, clean: true })
                }
                Connections { target: root; function onPaperNameChanged() { chipIcon.requestPaint() } }
              }
              MouseArea { id: chipMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pressStamp(chip.modelData) }
            }
          }
        }

        Item {
          width: parent.width
          height: throwButton.height
          Text {
            anchors.left: parent.left
            anchors.right: throwButton.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber(body.text.length) + "/" + Commons.I18n.formatNumber(1500) + "  ·  " + (root.svc ? root.svc.strings.t("compose.keys") : "")
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.38)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
          Rectangle {
            id: throwButton
            anchors.right: parent.right
            readonly property bool can: toField.text.length > 0 && body.text.trim().length > 0 && !root.toBlocked
            height: throwLabel.implicitHeight + 14
            width: throwLabel.implicitWidth + 26
            radius: height / 2
            color: can ? root.ink : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.25)
            Text {
              id: throwLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.svc ? root.svc.strings.t("compose.throw") : "Fold & throw"
              color: Flight.paperColor(root.paperName)
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: true
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; enabled: throwButton.can; onClicked: root.doThrow() }
          }
        }
      }
    }

    // ---- first time: sign in with GitHub
    Column {
      id: setupPage
      anchors.fill: parent
      visible: !root.ready
      spacing: 14
      focus: visible

      // checking | signin | starting | code | error | missing
      readonly property string step: {
        var s = root.svc
        if (!s) return "checking"
        if (s.linkState === "missing") return "missing"
        if (s.loginState === "code") return "code"
        if (s.loginState === "starting") return "starting"
        if (s.loginState === "error") return "error"
        if (s.linkState === "checking") return "checking"
        if (s.linkState === "offline") return "offline"
        return "signin"
      }
      function t(k) { return root.svc ? root.svc.strings.t(k) : "" }
      function act(a) {
        var s = root.svc
        if (!s) return
        if (a === "login") s.login()
        else if (a === "retry") s.retry()
        else if (a === "open") s.openLogin()
        else if (a === "copy") s.copyCode()
        else if (a === "cancel") s.cancelLogin()
        else if (a === "install") s.installMissing()
        else if (a === "safety") s.openSafety()
      }
      readonly property var actions: {
        var st = step
        if (st === "signin") return [["login", "setup.signIn"], ["safety", "setup.safety"]]
        if (st === "starting") return [["cancel", "setup.cancel"]]
        if (st === "code") return [["open", "setup.openAgain"], ["copy", "setup.copyCode"], ["cancel", "setup.cancel"]]
        if (st === "missing") return root.svc && root.svc.installing ? [["retry", "setup.retry"]] : [["install", "setup.install"], ["retry", "setup.retry"]]
        if (st === "error" || st === "offline") return [["retry", "setup.retry"]]
        return []
      }
      Keys.onReturnPressed: if (actions.length) act(actions[0][0])
      Keys.onEnterPressed: if (actions.length) act(actions[0][0])
      Keys.onEscapePressed: {
        if (step === "code" || step === "starting") root.svc.cancelLogin()
        else root.dismissed()
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: setupPage.t("setup.title")
        color: root.ink
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle + 8
        font.bold: true
      }

      // why you are here again, when it is not the first time
      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        visible: text !== "" && (setupPage.step === "signin" || setupPage.step === "error")
        color: root.ink
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        lineHeight: 1.2
        text: {
          var s = root.svc
          if (!s) return ""
          if (s.signedOutReason === "revoked") return setupPage.t("setup.revoked")
          if (s.signedOutReason === "noscope") return setupPage.t("setup.error.noscope")
          if (s.migrating) return setupPage.t("setup.migrate")
          return ""
        }
      }

      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        visible: setupPage.step === "signin" || setupPage.step === "starting" || setupPage.step === "error"
        text: setupPage.t("setup.intro")
        color: root.inkSoft
        font.family: Style.font.family
        font.pixelSize: Style.font.body + 1
        lineHeight: 1.2
      }

      // ---- the code to type on GitHub
      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        visible: setupPage.step === "code"
        text: setupPage.t("setup.codeIntro")
        color: root.inkSoft
        font.family: Style.font.family
        font.pixelSize: Style.font.body + 1
        lineHeight: 1.2
      }
      Rectangle {
        visible: setupPage.step === "code"
        width: parent.width
        height: codeText.implicitHeight + 26
        radius: 10
        color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.06)
        border.width: 1
        border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.22)
        Text {
          id: codeText
          anchors.centerIn: parent
          textFormat: Text.PlainText
          // a code reads left to right in every language
          text: root.svc ? "\u2066" + root.svc.loginCode + "\u2069" : ""
          color: root.ink
          font.family: "monospace"
          font.pixelSize: Math.round(Math.min(root.sheetW * 0.1, Style.font.subtitle + 22))
          font.bold: true
          font.letterSpacing: 3
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: setupPage.act("copy") }
      }
      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        visible: setupPage.step === "code"
        text: setupPage.t(root.svc && root.svc.codeCopied ? "setup.copied" : "setup.waiting")
        color: root.svc && root.svc.codeCopied ? "#2f8a55" : root.inkSoft
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        lineHeight: 1.2
      }

      // ---- what is happening, or what went wrong
      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        visible: text !== ""
        readonly property bool bad: setupPage.step === "error" || setupPage.step === "missing" || setupPage.step === "offline"
        color: bad ? "#b3261e" : root.inkSoft
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        lineHeight: 1.2
        text: {
          var s = root.svc
          if (!s) return ""
          var st = setupPage.step
          if (st === "checking") return setupPage.t("setup.checking")
          if (st === "starting") return setupPage.t("setup.starting")
          if (st === "error") return setupPage.t("setup.error." + s.loginError)
          if (st === "offline") return setupPage.t("setup.error.offline")
          if (st === "missing") return setupPage.t(s.installing ? "setup.installing" : "setup.missing").split("%tool").join(s.missingTool)
          return ""
        }
      }

      Flow {
        width: parent.width
        spacing: 8
        Repeater {
          model: setupPage.actions
          Rectangle {
            required property var modelData
            required property int index
            height: bl.implicitHeight + (index === 0 ? 16 : 12)
            width: bl.implicitWidth + (index === 0 ? 30 : 22)
            radius: height / 2
            color: index === 0 ? root.ink : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, bm.containsMouse ? 0.14 : 0.08)
            Behavior on color { ColorAnimation { duration: Style.duration(120) } }
            Text {
              id: bl
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: setupPage.t(parent.modelData[1])
              color: parent.index === 0 ? Flight.paperColor(root.paperName) : root.ink
              font.family: Style.font.family
              font.pixelSize: Style.font.body + (parent.index === 0 ? 1 : 0)
              font.bold: parent.index === 0
            }
            MouseArea {
              id: bm
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: setupPage.act(parent.modelData[0])
            }
          }
        }
      }

      // what signing in lets Paper Planes do, and what it never touches
      Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        visible: setupPage.step === "signin" || setupPage.step === "error"
        text: setupPage.t("setup.privacy")
        color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.5)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        lineHeight: 1.25
      }
    }
  }

  Keys.onEscapePressed: if (!folding) dismissed()
}
