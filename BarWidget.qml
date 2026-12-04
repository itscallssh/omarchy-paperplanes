import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A paper plane in the bar that tells you what your planes are doing:
// one coming in, ones waiting for you to open, one you are sending, one
// still in the air, and the moment yours lands or is opened.
// Click for the quick throw (@name, a line, Enter); right-click to open the
// newest plane waiting for you; middle-click for your letters. `omarchy-shell shell toggle <id>` (Super+Shift+P
// once bound) opens the quick throw from anywhere.
BarWidget {
  id: root
  moduleName: "io.github.itscallssh.paperplanes"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var service: bar && bar.shell && typeof bar.shell.serviceFor === "function" ? bar.shell.serviceFor(moduleName) : null

  onSettingsChanged: if (service && service.configure) service.configure(settings)
  onServiceChanged: if (service && service.configure) service.configure(settings)

  // the shell's summon/toggle route
  readonly property bool opened: !!service && (service.quickOpen || service.composerOpen || service.lettersOpen)
  function open() { if (service) service.quick() }
  function close() { if (service) { service.closeQuick(); service.closeComposer(); service.closeLetters() } }

  readonly property string barState: service ? service.barState : "setup"
  readonly property int unread: service ? service.unreadCount : 0

  readonly property var glyphs: ({
    setup: "\u{F1165}",      // send-outline
    broken: "\u{F1165}",
    offline: "\u{F0164}",    // cloud-off
    ready: "\u{F048A}",      // send
    sending: "\u{F1163}",    // send-clock
    queued: "\u{F1164}",     // send-clock-outline
    sent: "\u{F048A}",
    waiting: "\u{F1164}",    // send-clock-outline
    landed: "\u{F1161}",     // send-check
    opened: "\u{F012D}",     // check-all
    incoming: "\u{F05D4}",   // airplane-landing
    unread: "\u{F05D4}"
  })

  readonly property string tip: {
    if (!service) return strings.t("title")
    var st = barState
    if (st === "unread") return strings.tn("tooltip.waiting", unread).split("%1").join(Commons.I18n.formatNumber(unread))
    if (st === "waiting") return strings.tn("tooltip.inflight", service.inFlightCount).split("%1").join(Commons.I18n.formatNumber(service.inFlightCount))
    if (st === "ready") return strings.t("tooltip.ready").split("%1").join(service.user)
    return strings.t("tooltip." + st).split("%1").join(service.lastSentTo || "")
  }

  // moving only while something is moving
  property real pulse: 1
  SequentialAnimation on pulse {
    running: root.barState === "sending" || root.barState === "incoming"
    loops: Animation.Infinite
    NumberAnimation { to: 0.35; duration: Style.duration(520); easing.type: Easing.InOutSine }
    NumberAnimation { to: 1; duration: Style.duration(520); easing.type: Easing.InOutSine }
    onRunningChanged: if (!running) root.pulse = 1
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyphs[root.barState] || "\u{F048A}"
    tooltipText: root.tip
    dimmed: root.barState === "setup" || root.barState === "offline" || root.barState === "broken"
    opacity: root.pulse
    fixedWidth: root.vertical ? root.barSize : Style.bar.iconSlot
    fixedHeight: root.vertical ? Style.bar.iconSlot : root.barSize
    onPressed: function(mouseButton) {
      if (!root.service) return
      if (mouseButton === Qt.RightButton) {
        var list = root.service.resting.filter(function(p) { return !p.opened })
        if (!list.length) list = root.service.resting
        if (list.length) root.service.read(list[list.length - 1].id, true)
        else root.service.compose("")
      } else if (mouseButton === Qt.MiddleButton) {
        if (root.service.lettersOpen) root.service.closeLetters()
        else root.service.letters("")
      } else if (root.service.quickOpen) {
        root.service.closeQuick()
      } else {
        root.service.quick()
      }
    }

    // a red seal for planes you haven't opened, with how many when it's more than one
    Rectangle {
      visible: root.unread > 0
      readonly property bool many: root.unread > 1
      width: many ? Math.max(12, count.implicitWidth + 6) : 7
      height: many ? 12 : 7
      radius: height / 2
      color: "#d9503f"
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.rightMargin: Math.max(1, (parent.width - Style.bar.iconCanvas) / 2 - (many ? 6 : 2))
      anchors.topMargin: Math.max(1, (parent.height - Style.bar.iconCanvas) / 2 - (many ? 4 : 1))
      Text {
        id: count
        visible: parent.many
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: Commons.I18n.formatNumber(Math.min(9, root.unread)) + (root.unread > 9 ? "+" : "")
        color: "white"
        font.family: Style.font.family
        font.pixelSize: 8
        font.bold: true
      }
    }
    // a small green tick for a moment when yours lands or is read
    Rectangle {
      visible: root.barState === "landed" || root.barState === "opened"
      width: 6; height: 6; radius: 3
      color: "#5fb37a"
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.rightMargin: Math.max(1, (parent.width - Style.bar.iconCanvas) / 2 - 2)
      anchors.bottomMargin: Math.max(1, (parent.height - Style.bar.iconCanvas) / 2 - 1)
    }
  }
}
