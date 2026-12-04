import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons

// Who you are throwing to: their GitHub picture, and whether they have Paper
// Planes (a paperplanes.json card on their GitHub) and are online right now.
// When they don't have it, one tap copies an invite for them.
Item {
  id: root

  property var svc: null
  property string name: ""
  property color ink: "#2b2b2b"
  property int size: 22
  property color buttonColor: ink
  property color buttonText: "white"
  property int lines: 2

  readonly property bool valid: !!svc && svc.validName(name)
  readonly property var info: valid ? svc.person(name) : null
  readonly property string state: info ? info.state : ""
  // no card on their GitHub: they haven't got Paper Planes (or the name is a
  // typo of a friend who hasn't). Either way, an invite is the next step.
  // an older Paper Planes: the same button copies how to update instead
  readonly property bool needsInvite: state === "noplanes" || state === "nouser" || state === "old"
  readonly property bool blocked: state === "nouser" || state === "noplanes" || state === "old"

  visible: valid && state !== ""
  // on a narrow sheet the invite button goes under the words
  readonly property bool stacked: width < 400
  implicitHeight: stacked ? Math.max(size, line.implicitHeight) + (invite.visible ? invite.height + 6 : 0)
                          : Math.max(size, line.implicitHeight, invite.visible ? invite.height : 0)

  Item {
    id: face
    width: root.size; height: root.size
    y: root.stacked ? 0 : (root.height - height) / 2
    visible: root.state !== "nouser"
    Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.12) }
    Image {
      id: avatar
      anchors.fill: parent
      visible: false
      asynchronous: true
      cache: true
      sourceSize: Qt.size(root.size * 2, root.size * 2)
      source: root.valid && root.state !== "nouser" ? "https://github.com/" + root.name + ".png?size=" + (root.size * 2) : ""
    }
    Rectangle { id: mask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
    MultiEffect {
      anchors.fill: parent
      source: avatar
      visible: avatar.status === Image.Ready
      maskEnabled: true
      maskSource: mask
    }
    // online: a green dot on the picture
    Rectangle {
      visible: root.state === "online"
      width: root.size * 0.36; height: width; radius: width / 2
      color: "#3fb36b"
      border.width: 1.5; border.color: "white"
      anchors.right: parent.right; anchors.bottom: parent.bottom
      anchors.rightMargin: -1; anchors.bottomMargin: -1
    }
  }

  Text {
    id: line
    anchors.left: face.visible ? face.right : parent.left
    anchors.leftMargin: face.visible ? 8 : 0
    anchors.right: invite.visible && !root.stacked ? invite.left : parent.right
    anchors.rightMargin: invite.visible && !root.stacked ? 8 : 0
    y: root.stacked ? Math.max(0, (root.size - implicitHeight) / 2) : (root.height - height) / 2
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    maximumLineCount: root.lines
    elide: Text.ElideRight
    text: root.svc && root.state ? root.svc.strings.t("who." + root.state).split("%1").join(root.name) : ""
    color: root.blocked ? "#b2402f" : (root.state === "online" ? "#2f8a55" : Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.62))
    font.family: Style.font.family
    font.pixelSize: Style.font.caption + 1
  }

  Rectangle {
    id: invite
    visible: root.needsInvite
    x: root.stacked ? line.x : root.width - width
    y: root.stacked ? Math.max(root.size, line.y + line.implicitHeight) + 6 : (root.height - height) / 2
    height: inviteLabel.implicitHeight + 10
    width: inviteLabel.implicitWidth + 20
    radius: height / 2
    color: copied ? "#3fb36b" : root.buttonColor
    property bool copied: false
    Text {
      id: inviteLabel
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: root.svc ? root.svc.strings.t(invite.copied ? "who.copied" : (root.state === "old" ? "who.update" : "who.invite")) : ""
      color: invite.copied ? "white" : root.buttonText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.bold: true
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: { root.svc.copyInvite(root.name); invite.copied = true }
    }
  }
  onNameChanged: invite.copied = false
}
