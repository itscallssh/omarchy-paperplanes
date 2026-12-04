import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import "Flight.js" as Flight

// Your letters. Everyone you've thrown planes to or caught them from, newest
// conversation first, and the whole conversation with each of them, on the
// papers they were written on. Add someone as a friend from here, open a plane
// that is still resting on your desk, or write back without leaving.
// Everything here lives on this computer only (history.json).
Item {
  id: root

  property var service: null
  property bool active: false
  signal dismissed()

  readonly property var svc: service
  readonly property color fg: Commons.Color.popups.text
  readonly property color bg: Commons.Color.popups.background
  readonly property color accent: Commons.Color.accent
  function a(c, o) { return Qt.rgba(c.r, c.g, c.b, o) }
  function t(k) { return svc ? svc.strings.t(k) : "" }

  property real shown: 0
  property string who: ""
  property bool confirmForget: false
  property bool confirmSignOut: false

  // people: conversations first, then friends you haven't written with yet
  readonly property var people: {
    if (!svc) return []
    var list = [], seen = {}
    var th = svc.threads
    for (var i = 0; i < th.length; i++) { list.push({ name: th[i].name, last: th[i].last, unread: th[i].unread }); seen[th[i].name.toLowerCase()] = true }
    var pins = svc.pinned
    for (var j = pins.length - 1; j >= 0; j--) if (!seen[String(pins[j]).toLowerCase()]) list.push({ name: pins[j], last: null, unread: 0 })
    return list
  }
  readonly property var letters: svc && who ? svc.lettersWith(who) : []
  readonly property bool isFriend: !!svc && !!who && (svc.pinned, svc.isFriend(who))
  readonly property bool canWrite: !!svc && !!who && (svc.linkState === "linked" || svc.linkState === "offline")

  onActiveChanged: {
    if (active) {
      who = svc ? svc.lettersWho : ""
      confirmForget = false
      confirmSignOut = false
      reply.text = ""
      showOut.stop()
      shown = 0; showIn.restart()
      Qt.callLater(function() { reply.forceActiveFocus(); thread.positionViewAtEnd() })
    } else {
      // the window stays mapped, so this has to take itself away
      showIn.stop()
      reply.focus = false
      showOut.restart()
    }
  }
  visible: active || shown > 0
  NumberAnimation { id: showIn; target: root; property: "shown"; from: 0; to: 1; duration: Style.duration(260); easing.type: Easing.OutQuint }
  NumberAnimation { id: showOut; target: root; property: "shown"; to: 0; duration: Style.duration(160); easing.type: Easing.OutCubic }
  readonly property bool windowActive: Window.active
  onWindowActiveChanged: if (windowActive && active) reply.forceActiveFocus()
  Keys.onEscapePressed: function(event) { root.dismissed(); event.accepted = true }

  function pickPerson(n) {
    who = n
    confirmForget = false
    if (svc) svc.lettersWho = n
    Qt.callLater(function() { thread.positionViewAtEnd(); reply.forceActiveFocus() })
  }
  onLettersChanged: Qt.callLater(function() { thread.positionViewAtEnd() })

  function clock(ts) {
    var d = new Date(ts * 1000), now = new Date()
    var today = d.toDateString() === now.toDateString()
    return Qt.formatDateTime(d, today ? "HH:mm" : "yyyy-MM-dd HH:mm")
  }
  function day(ts) {
    var d = new Date(ts * 1000), now = new Date()
    return Qt.formatDateTime(d, d.toDateString() === now.toDateString() ? "HH:mm" : "yyyy-MM-dd")
  }
  function line(x) {
    if (!x) return t("letters.noneYet")
    var s = String(x.text || "").replace(/\s+/g, " ").trim()
    return (x.dir === "out" ? t("letters.you") + " " : "") + s
  }
  function throwReply() {
    if (!canWrite) return
    var text = reply.text
    if (!text.trim()) return
    var p = reply.mapToItem(root, reply.width * 0.85, reply.height / 2)
    if (svc.replyFromLetters(who, text, p.x, p.y)) reply.text = ""
    else nudge.restart()
  }

  // a veil, click outside to close
  Rectangle {
    anchors.fill: parent
    color: "black"
    opacity: 0.42 * root.shown
    MouseArea { anchors.fill: parent; onClicked: root.dismissed() }
  }

  Rectangle {
    id: card
    width: Math.min(parent.width * 0.86, 920)
    height: Math.min(parent.height * 0.8, 620)
    x: (parent.width - width) / 2
    y: (parent.height - height) / 2 + (1 - root.shown) * 16
    opacity: root.shown
    radius: 14
    color: root.bg
    border.width: 1
    border.color: root.a(root.fg, 0.12)
    MouseArea { anchors.fill: parent }

    // ------------------------------------------------ people
    Item {
      id: side
      width: Math.min(280, card.width * 0.36)
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.left: parent.left

      Text {
        id: title
        x: 18; y: 16
        textFormat: Text.PlainText
        text: root.t("letters.title")
        color: root.fg
        font.family: Style.font.family
        font.pixelSize: Style.font.body + 4
        font.bold: true
      }
      // you: who this computer is signed in as, GitHub's page for that
      // sign-in (with its Revoke button), and signing out
      Column {
        id: account
        anchors.left: parent.left; anchors.leftMargin: 18
        anchors.right: parent.right; anchors.rightMargin: 14
        anchors.bottom: parent.bottom; anchors.bottomMargin: 14
        spacing: 8
        visible: !!root.svc && root.svc.user !== ""
        Rectangle { width: parent.width; height: 1; color: root.a(root.fg, 0.1) }
        Row {
          spacing: 8
          Face { anchors.verticalCenter: parent.verticalCenter; name: root.svc ? root.svc.user : ""; size: 22; ink: root.fg }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            width: account.width - 30
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.svc ? "@" + root.svc.user : ""
            color: root.a(root.fg, 0.8)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption + 1
            font.bold: true
          }
        }
        Text {
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: root.t(root.svc && root.svc.authVia === "gh" ? "account.viaGh" : "account.viaDevice")
          color: root.a(root.fg, 0.5)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          lineHeight: 1.2
        }
        Flow {
          width: parent.width
          spacing: 6
          Pill {
            label: root.t("account.access")
            fg: root.fg; accent: root.accent; bg: root.bg
            onClicked: root.svc.openAccess()
          }
          Pill {
            label: root.t("account.safety")
            fg: root.fg; accent: root.accent; bg: root.bg
            onClicked: root.svc.openSafety()
          }
          Pill {
            label: root.confirmSignOut ? root.t("account.signOutSure") : root.t("account.signOut")
            danger: root.confirmSignOut
            fg: root.fg; accent: root.accent; bg: root.bg
            onClicked: {
              if (!root.confirmSignOut) { root.confirmSignOut = true; return }
              root.confirmSignOut = false
              root.svc.logout()
            }
          }
        }
      }
      ListView {
        id: peopleList
        anchors.top: title.bottom
        anchors.topMargin: 10
        anchors.bottom: account.top
        anchors.bottomMargin: 6
        x: 8
        width: parent.width - 16
        clip: true
        spacing: 2
        model: root.people
        boundsBehavior: Flickable.StopAtBounds
        delegate: Rectangle {
          id: row
          required property var modelData
          readonly property bool current: !!root.who && modelData.name.toLowerCase() === root.who.toLowerCase()
          width: peopleList.width
          height: 52
          radius: 9
          color: current ? root.a(root.accent, 0.2) : (rowMouse.containsMouse ? root.a(root.fg, 0.06) : "transparent")
          Face { id: rowFace; x: 8; anchors.verticalCenter: parent.verticalCenter; name: row.modelData.name; size: 32; ink: root.fg }
          Text {
            id: rowName
            anchors.left: rowFace.right; anchors.leftMargin: 10
            anchors.right: rowWhen.left; anchors.rightMargin: 6
            y: 9
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: "@" + row.modelData.name + (root.svc && (root.svc.pinned, root.svc.isFriend(row.modelData.name)) ? "  \u2605" : "")
            color: root.fg
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
          }
          Text {
            id: rowWhen
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.baseline: rowName.baseline
            textFormat: Text.PlainText
            text: row.modelData.last ? root.day(row.modelData.last.ts) : ""
            color: root.a(root.fg, 0.5)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
          Text {
            anchors.left: rowName.left
            anchors.right: unreadDot.visible ? unreadDot.left : parent.right
            anchors.rightMargin: 10
            anchors.top: rowName.bottom; anchors.topMargin: 2
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            text: root.line(row.modelData.last)
            color: root.a(root.fg, 0.6)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption + 1
          }
          Rectangle {
            id: unreadDot
            visible: row.modelData.unread > 0
            width: 8; height: 8; radius: 4
            color: "#d9503f"
            anchors.right: parent.right; anchors.rightMargin: 12
            y: 32
          }
          MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pickPerson(row.modelData.name) }
        }
      }
      Text {
        visible: root.people.length === 0
        anchors.centerIn: parent
        width: parent.width - 40
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.t("letters.empty")
        color: root.a(root.fg, 0.55)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption + 1
      }
    }
    Rectangle { x: side.width; width: 1; height: parent.height; color: root.a(root.fg, 0.1) }

    // ------------------------------------------------ one conversation
    Item {
      id: main
      anchors.left: side.right
      anchors.leftMargin: 1
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      visible: !!root.who

      Item {
        id: head
        width: parent.width
        height: 64
        Face { id: headFace; x: 18; anchors.verticalCenter: parent.verticalCenter; name: root.who; size: 38; ink: root.fg }
        Text {
          anchors.left: headFace.right; anchors.leftMargin: 12
          anchors.right: actions.left; anchors.rightMargin: 10
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: root.who ? "@" + root.who : ""
          color: root.fg
          font.family: Style.font.family
          font.pixelSize: Style.font.body + 3
          font.bold: true
        }
        Row {
          id: actions
          anchors.right: parent.right; anchors.rightMargin: 16
          anchors.verticalCenter: parent.verticalCenter
          spacing: 8
          Pill {
            label: root.isFriend ? root.t("letters.friend") : root.t("letters.addFriend")
            filled: !root.isFriend
            fg: root.fg; accent: root.accent; bg: root.bg
            visible: !!root.svc && !!root.who && root.who.toLowerCase() !== String(root.svc.user).toLowerCase()
            onClicked: root.isFriend ? root.svc.removeFriend(root.who) : root.svc.addFriend(root.who)
          }
          Pill {
            label: root.t("letters.sheet")
            fg: root.fg; accent: root.accent; bg: root.bg
            visible: root.canWrite
            onClicked: root.svc.compose(root.who)
          }
          Pill {
            label: root.confirmForget ? root.t("letters.forgetSure") : root.t("letters.forget")
            danger: root.confirmForget
            fg: root.fg; accent: root.accent; bg: root.bg
            visible: root.letters.length > 0
            onClicked: {
              if (!root.confirmForget) { root.confirmForget = true; return }
              root.svc.forgetThread(root.who)
              root.confirmForget = false
            }
          }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.a(root.fg, 0.08) }
      }

      ListView {
        id: thread
        anchors.top: head.bottom
        anchors.bottom: foot.top
        width: parent.width
        clip: true
        spacing: 10
        topMargin: 14
        bottomMargin: 14
        boundsBehavior: Flickable.StopAtBounds
        model: root.letters
        delegate: Item {
          id: msg
          required property var modelData
          readonly property bool mine: modelData.dir === "out"
          readonly property bool waiting: !mine && !!root.svc && root.svc.onDesk(modelData.id) && (root.svc.resting, true)
          width: thread.width
          height: bubble.height + meta.implicitHeight + 4
          Rectangle {
            id: bubble
            readonly property real maxW: Math.min(thread.width * 0.72, 460)
            width: Math.min(maxW, body.implicitWidth + 28)
            height: body.implicitHeight + 22
            x: msg.mine ? msg.width - width - 18 : 18
            radius: 10
            color: Flight.paperColor(msg.modelData.paper)
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, 0.08)
            // airmail paper keeps its red and blue edge
            Rectangle {
              visible: msg.modelData.paper === "airmail"
              width: 3; radius: 1.5
              anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.margins: 8
              x: msg.mine ? parent.width - 7 : 4
              gradient: Gradient { GradientStop { position: 0; color: "#c8453a" } GradientStop { position: 0.5; color: "#c8453a" } GradientStop { position: 0.5001; color: "#2c4a9a" } GradientStop { position: 1; color: "#2c4a9a" } }
            }
            Text {
              id: body
              x: 14; y: 11
              width: Math.min(implicitWidth, bubble.maxW - 28)
              textFormat: Text.PlainText
              wrapMode: Text.Wrap
              text: msg.modelData.text
              color: Flight.inkFor(msg.modelData.paper)
              font.family: Style.font.family
              font.pixelSize: Style.font.body + 1
            }
          }
          Row {
            id: meta
            anchors.top: bubble.bottom
            anchors.topMargin: 4
            x: msg.mine ? msg.width - width - 20 : 20
            spacing: 8
            Text {
              textFormat: Text.PlainText
              text: root.clock(msg.modelData.ts) + (msg.mine && msg.modelData.state ? "  \u00b7  " + root.t("letters.state." + msg.modelData.state) : "")
              color: msg.modelData.state === "failed" ? "#d0604f" : root.a(root.fg, 0.5)
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
            Text {
              visible: msg.waiting
              textFormat: Text.PlainText
              text: root.t("letters.onDesk")
              color: root.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
              MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.svc.read(msg.modelData.id, false) }
            }
          }
        }
      }
      Text {
        visible: root.letters.length === 0
        anchors.centerIn: thread
        width: thread.width - 60
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        text: root.t("letters.threadEmpty").split("%1").join(root.who)
        color: root.a(root.fg, 0.55)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption + 1
      }

      // write back without leaving
      Item {
        id: foot
        anchors.bottom: parent.bottom
        width: parent.width
        height: root.canWrite ? Math.min(140, reply.contentHeight + 22) + 22 : 0
        visible: root.canWrite
        property real shakeX: 0
        SequentialAnimation {
          id: nudge
          NumberAnimation { target: foot; property: "shakeX"; to: -7; duration: Style.duration(50) }
          NumberAnimation { target: foot; property: "shakeX"; to: 6; duration: Style.duration(70) }
          NumberAnimation { target: foot; property: "shakeX"; to: 0; duration: Style.duration(80); easing.type: Easing.OutCubic }
        }
        Rectangle { width: parent.width; height: 1; color: root.a(root.fg, 0.08) }
        Rectangle {
          id: box
          x: 16 + foot.shakeX
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - 32 - send.width - 10
          height: parent.height - 22
          radius: 10
          color: root.a(root.fg, 0.05)
          border.width: 1
          border.color: reply.activeFocus ? root.a(root.accent, 0.6) : root.a(root.fg, 0.14)
          Flickable {
            id: replyFlick
            anchors.fill: parent
            anchors.margins: 11
            contentHeight: reply.contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
              id: reply
              width: replyFlick.width
              textFormat: TextEdit.PlainText
              wrapMode: TextEdit.Wrap
              color: root.fg
              selectionColor: root.a(root.accent, 0.4)
              font.family: Style.font.family
              font.pixelSize: Style.font.body + 1
              onCursorRectangleChanged: {
                var r = cursorRectangle
                if (r.y < replyFlick.contentY) replyFlick.contentY = r.y
                else if (r.y + r.height > replyFlick.contentY + replyFlick.height) replyFlick.contentY = r.y + r.height - replyFlick.height
              }
              onTextChanged: if (text.length > 1500) { var p = cursorPosition; text = text.slice(0, 1500); cursorPosition = Math.min(p, 1500) }
              Keys.onPressed: function(event) {
                var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                if (enter && !(event.modifiers & Qt.ShiftModifier)) { root.throwReply(); event.accepted = true }
                else if (event.key === Qt.Key_Escape) { root.dismissed(); event.accepted = true }
              }
              Text {
                visible: !reply.text
                textFormat: Text.PlainText
                text: root.t("letters.replyHint").split("%1").join(root.who)
                color: root.a(root.fg, 0.4)
                font: reply.font
              }
            }
          }
        }
        Pill {
          id: send
          anchors.right: parent.right; anchors.rightMargin: 16
          anchors.verticalCenter: parent.verticalCenter
          label: root.t("letters.throw")
          filled: true
          fg: root.fg; accent: root.accent; bg: root.bg
          enabled: !!reply.text.trim()
          opacity: enabled ? 1 : 0.5
          onClicked: root.throwReply()
        }
      }
    }
    Text {
      visible: !root.who && root.people.length > 0
      anchors.centerIn: main
      textFormat: Text.PlainText
      text: root.t("letters.pick")
      color: root.a(root.fg, 0.5)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption + 1
    }
  }

  // ---------------------------------------------------------- small parts

  component Face: Item {
    id: face
    property string name: ""
    property int size: 32
    property color ink: "white"
    width: size; height: size
    Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.rgba(face.ink.r, face.ink.g, face.ink.b, 0.12) }
    // their initial, under the picture until it arrives (or when it never does)
    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: face.name ? face.name.charAt(0).toUpperCase() : ""
      color: Qt.rgba(face.ink.r, face.ink.g, face.ink.b, 0.6)
      font.family: Style.font.family
      font.pixelSize: Math.round(face.size * 0.42)
      font.bold: true
    }
    Image {
      id: pic
      anchors.fill: parent
      visible: false
      asynchronous: true
      cache: true
      sourceSize: Qt.size(face.size * 2, face.size * 2)
      source: /^[A-Za-z0-9-]{1,39}$/.test(face.name) ? "https://github.com/" + face.name + ".png?size=" + (face.size * 2) : ""
    }
    Rectangle { id: round; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
    MultiEffect { anchors.fill: parent; source: pic; visible: pic.status === Image.Ready; maskEnabled: true; maskSource: round }
  }

  component Pill: Rectangle {
    id: pill
    property string label: ""
    property bool filled: false
    property bool danger: false
    property color fg: "white"
    property color accent: "steelblue"
    property color bg: "black"
    signal clicked()
    height: pillText.implicitHeight + 12
    width: pillText.implicitWidth + 24
    radius: height / 2
    color: danger ? "#c8453a" : (filled ? (pillMouse.containsMouse ? accent : Qt.rgba(accent.r, accent.g, accent.b, 0.88))
                                        : (pillMouse.containsMouse ? Qt.rgba(fg.r, fg.g, fg.b, 0.12) : Qt.rgba(fg.r, fg.g, fg.b, 0.06)))
    border.width: filled || danger ? 0 : 1
    border.color: Qt.rgba(fg.r, fg.g, fg.b, 0.18)
    Text {
      id: pillText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: pill.label
      color: pill.filled || pill.danger ? pill.bg : pill.fg
      font.family: Style.font.family
      font.pixelSize: Style.font.caption + 1
      font.bold: true
    }
    MouseArea { id: pillMouse; anchors.fill: parent; hoverEnabled: true; enabled: pill.enabled; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
  }
}
