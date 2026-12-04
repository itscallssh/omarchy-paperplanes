import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Flight.js" as Flight
import "Ink.js" as Ink

// A plane you clicked: it lifts off the floor, unfolds in the air, and lies
// open in front of you with its creases still in it. Keep it and it folds
// back and returns to its spot; throw one back and you are writing to the
// sender; let it go and it drifts away.
Item {
  id: root

  property var service: null
  property var plane: null
  // the plane most likely to be opened next (the one under the pointer, else
  // the newest). Its sheet is painted ahead of time, so a click opens at once
  property var preloadPlane: null
  readonly property var sheetPlane: shownPlane || preloadPlane
  readonly property string sheetKey: sheetPlane ? sheetPlane.id + ":" + sheetPlane.paper + ":" + Math.round(sheetW) : ""
  onSheetKeyChanged: paintSheetLater()
  property real length: 150
  property real floorY: height - 3
  signal replyRequested(string to)
  signal letGo(string id)
  signal closed()

  readonly property var svc: service
  property var shownPlane: null      // kept while it folds back after plane is cleared
  property real t: 0                 // 0 on the floor as a dart, 1 open in front of you
  property real away: 0              // letting go: 0 here, 1 gone
  property bool closing: false
  property string pending: ""        // what to do once it has folded: keep | reply

  readonly property string paperName: sheetPlane ? sheetPlane.paper : "airmail"
  readonly property color ink: Flight.inkFor(paperName)
  readonly property string stampName: sheetPlane && Ink.valid(sheetPlane.stamp) ? sheetPlane.stamp : ""

  readonly property real sheetH: Math.round(Math.min(640, height * 0.64))
  readonly property real sheetW: Math.round(sheetH * 0.714)
  readonly property real sheetX: Math.round((width - sheetW) / 2)
  readonly property real sheetY: Math.round((height - sheetH) / 2 - height * 0.02)

  onPlaneChanged: {
    if (plane) {
      shownPlane = plane
      closing = false
      away = 0
      t = 0
      openUp.restart()
      Qt.callLater(function() { keyCatcher.forceActiveFocus() })
    }
  }

  SequentialAnimation {
    id: openUp
    NumberAnimation { target: root; property: "t"; from: 0; to: 1; duration: Style.duration(480); easing.type: Easing.OutCubic }
  }
  SequentialAnimation {
    id: foldBack
    NumberAnimation { target: root; property: "t"; to: 0; duration: Style.duration(440); easing.type: Easing.InOutCubic }
    ScriptAction { script: root.finish() }
  }
  SequentialAnimation {
    id: drift
    NumberAnimation { target: root; property: "away"; from: 0; to: 1; duration: Style.duration(480); easing.type: Easing.OutCubic }
    ScriptAction { script: { var id = root.shownPlane.id; root.closing = false; root.shownPlane = null; root.letGo(id) } }
  }

  function keep() { if (closing || !shownPlane) return; closing = true; pending = "keep"; foldBack.restart() }
  function reply() { if (closing || !shownPlane) return; closing = true; pending = "reply"; foldBack.restart() }
  signal blockRequested(string from)
  // never hear from them again: the plane drifts off like Let it go
  function block() { if (closing || !shownPlane) return; blockRequested(shownPlane.from); release() }
  function release() { if (closing || !shownPlane) return; closing = true; drift.restart() }
  function finish() {
    var to = shownPlane ? shownPlane.from : ""
    var what = pending
    closing = false
    shownPlane = null
    pending = ""
    if (what === "reply") replyRequested(to)
    else closed()
  }

  // the plane is drawn on a small canvas that travels with it; the opened
  // sheet is drawn once and only moved, faded and turned after that
  property bool stamped: false
  onTChanged: {
    if (t < 0.985 && shownPlane) {
      var at = planeAt()
      planeCanvas.x = Math.round(at.x - planeCanvas.width / 2)
      planeCanvas.y = Math.round(at.y - planeCanvas.height / 2)
      planeCanvas.requestPaint()
    }
    if (t > 0.9 && !stamped && !closing && stampName) { stamped = true; stampMark.strike() }
    if (t < 0.5) stamped = false
  }
  // a Canvas skips paints while it is hidden or has no size, so the sheet is
  // repainted whenever any of those settle, and again as it starts to show
  function paintSheetLater() { Qt.callLater(function () { sheetCanvas.requestPaint() }) }
  onSheetHChanged: paintSheetLater()

  Rectangle {
    anchors.fill: parent
    color: "black"
    opacity: 0.3 * Flight.smooth(root.t) * (1 - root.away)
    MouseArea { anchors.fill: parent; enabled: root.t > 0.9; onClicked: root.keep() }
  }

  readonly property real flatL: sheetH / 1.008
  function planeAt() {
    var p = shownPlane
    var e = Flight.smooth(t)
    var startX = p.x, startY = floorY - length * 0.11
    var endX = sheetX + sheetW / 2, endY = sheetY + sheetH / 2
    // it rises off the floor before it opens, in a little arc
    var lift = Math.sin(Math.PI * Math.min(1, t * 1.1)) * height * 0.08
    return { x: startX + (endX - startX) * e, y: startY + (endY - startY) * e - lift, e: e }
  }

  Canvas {
    id: planeCanvas
    width: Math.ceil(root.flatL * 1.5)
    height: width
    visible: !!root.shownPlane && root.t < 0.985
    renderStrategy: Canvas.Cooperative
    onPaint: {
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var p = root.shownPlane
      if (!p) return
      var at = root.planeAt()
      ctx.save()
      ctx.translate(-x, -y)
      var unfold = Flight.smooth((root.t - 0.12) / 0.88)
      var L = root.length + (root.flatL - root.length) * at.e
      var pose = { dir: p.pose.dir, pitch: p.pose.pitch, yaw: p.pose.yaw * (1 - at.e), roll: p.pose.roll * (1 - at.e), depth: 1 }
      if (root.t < 0.2) Flight.paintShadow(ctx, at.x, root.floorY, root.length, root.floorY - at.y, 1 - root.t * 5)
      Flight.paintPlane(ctx, at.x, at.y, L, pose, p.paper, 1 - unfold)
      ctx.restore()
    }
  }

  readonly property int sheetPad: Math.ceil(sheetW * 0.12) + 12
  Canvas {
    id: sheetCanvas
    x: root.sheetX - root.sheetPad
    y: root.sheetY - root.sheetPad + root.away * root.height * 0.25
    width: root.sheetW + root.sheetPad * 2
    height: root.sheetH + root.sheetPad * 2
    rotation: root.away * 14
    opacity: Math.min(1, Math.max(0, (root.t - 0.9) / 0.085)) * (1 - root.away)
    // kept visible (at no opacity) while there is a sheet to have ready
    visible: !!root.sheetPlane
    renderStrategy: Canvas.Cooperative
    property string paintedFor: ""
    onVisibleChanged: if (visible) root.paintSheetLater()
    onWidthChanged: root.paintSheetLater()
    onAvailableChanged: if (available) root.paintSheetLater()
    onOpacityChanged: if (opacity > 0 && paintedFor !== root.sheetKey) root.paintSheetLater()
    onPaint: {
      if (paintedFor === root.sheetKey && root.sheetKey) return
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, width, height)
      var p = root.sheetPlane
      if (!p || width < 2 || height < 2) return
      paintedFor = root.sheetKey
      Flight.paintSheet(ctx, root.sheetPad, root.sheetPad, root.sheetW, root.sheetH, p.paper, p.id, 1)
    }
  }

  function ago(ts) {
    if (!svc) return ""
    var mins = Math.max(0, Math.round((Date.now() / 1000 - ts) / 60))
    if (mins < 1) return svc.strings.t("note.justNow")
    if (mins < 60) return svc.strings.tn("note.minutes", mins).arg(Commons.I18n.formatNumber(mins))
    var hours = Math.round(mins / 60)
    if (hours < 48) return svc.strings.tn("note.hours", hours).arg(Commons.I18n.formatNumber(hours))
    return new Date(ts * 1000).toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
  }

  Item {
    id: content
    x: root.sheetX + root.sheetW * 0.09
    y: root.sheetY + root.sheetH * 0.07 + root.away * root.height * 0.25
    width: root.sheetW * 0.82
    height: root.sheetH * 0.86
    opacity: Math.max(0, (root.t - 0.88) / 0.1) * (1 - root.away * 2)
    rotation: root.away * 14
    transformOrigin: Item.Center
    // visible at no opacity too, so the stamp is inked before the click
    visible: !!root.sheetPlane

    Text {
      id: fromLine
      width: parent.width - blockLink.width - 12
      textFormat: Text.PlainText
      elide: Text.ElideRight
      text: root.shownPlane ? "@" + root.shownPlane.from : ""
      color: root.ink
      font.family: Style.font.family
      font.pixelSize: Style.font.subtitle + 6
      font.bold: true
    }
    // quiet, in the corner: never hear from them again
    Text {
      id: blockLink
      anchors.right: parent.right
      anchors.verticalCenter: fromLine.verticalCenter
      textFormat: Text.PlainText
      text: root.svc ? root.svc.strings.t("note.block") : ""
      color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, blockArea.containsMouse ? 0.85 : 0.4)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption + 1
      font.underline: blockArea.containsMouse
      MouseArea { id: blockArea; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.block() }
    }
    Text {
      id: whenLine
      anchors.top: fromLine.bottom
      anchors.topMargin: 2
      textFormat: Text.PlainText
      text: root.shownPlane ? root.ago(root.shownPlane.ts) : ""
      color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.5)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption + 1
    }

    // a key this sender has never signed with before: maybe a new computer,
    // maybe not them
    Text {
      id: trustLine
      anchors.top: whenLine.bottom
      anchors.topMargin: visible ? 6 : 0
      width: parent.width
      visible: !!root.shownPlane && root.shownPlane.trust === "new"
      height: visible ? implicitHeight : 0
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      text: root.svc && root.shownPlane ? root.svc.strings.t("note.newKey").split("%1").join(root.shownPlane.from) : ""
      color: "#b3261e"
      font.family: Style.font.family
      font.pixelSize: Style.font.caption + 1
    }
    Flickable {
      id: flick
      anchors.top: trustLine.bottom
      anchors.topMargin: 18
      anchors.bottom: buttons.top
      anchors.bottomMargin: root.stampName ? stampMark.height * 0.7 + 8 : 14
      width: parent.width
      contentHeight: bodyText.paintedHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      TextEdit {
        id: bodyText
        width: flick.width
        readOnly: true
        selectByMouse: true
        textFormat: TextEdit.PlainText
        wrapMode: TextEdit.Wrap
        text: root.shownPlane ? root.shownPlane.text : ""
        color: root.ink
        selectionColor: Qt.rgba(0.2, 0.4, 0.8, 0.35)
        font.family: Style.font.family
        font.pixelSize: Style.font.body + 5
      }
    }

    // the sender's stamp, pressed at the foot of the letter
    StampInk {
      id: stampMark
      name: root.stampName
      seed: root.sheetPlane ? root.sheetPlane.id : ""
      paperName: root.paperName
      size: Math.round(root.sheetW * 0.27)
      word: root.svc && Ink.isWord(root.stampName) ? root.svc.strings.t(Ink.wordKey(root.stampName)) : ""
      x: parent.width - width + root.sheetW * 0.03
      y: buttons.y - height - 4
    }

    Flow {
      id: buttons
      anchors.bottom: parent.bottom
      width: parent.width
      spacing: 8
      layoutDirection: Qt.RightToLeft
      Repeater {
        model: [["reply", "note.reply"], ["keep", "note.keep"], ["release", "note.letGo"]]
        Rectangle {
          required property var modelData
          required property int index
          readonly property bool primary: index === 0
          height: lbl.implicitHeight + 12
          width: lbl.implicitWidth + 22
          radius: height / 2
          color: primary ? root.ink : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.08)
          Text {
            id: lbl
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: root.svc ? root.svc.strings.t(parent.modelData[1]) : ""
            color: parent.primary ? Flight.paperColor(root.paperName) : root.ink
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: parent.primary
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              var a = parent.modelData[0]
              if (a === "reply") root.reply()
              else if (a === "keep") root.keep()
              else if (a === "block") root.block()
              else root.release()
            }
          }
        }
      }
    }
  }

  Item {
    id: keyCatcher
    focus: true
    Keys.onEscapePressed: root.keep()
    Keys.onReturnPressed: root.reply()
  }
}
