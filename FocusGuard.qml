import QtQuick

// Makes sure a layer window that asks for the keyboard really gets it.
// The overlays stay mapped and only switch their keyboard mode when they
// open, and a compositor does not always hand the keyboard to a surface that
// was already there. Without the keyboard, Esc and typing never arrive and
// the sheet sits on screen. So: if the window is not active soon after it
// opens, unmap and map it again (a fresh exclusive surface always gets the
// keyboard). If even that fails, give up so it never stays stuck.
// Idle, nothing runs here.
Item {
  id: g

  property bool wanted: false   // the window is open and wants the keyboard
  property bool active: false   // Window.active of an item inside it
  property bool mapped: true    // bind the window's visible to this
  property int tries: 0
  signal gaveUp()

  onWantedChanged: {
    tries = 0
    mapped = true
    if (wanted) check.restart()
    else check.stop()
  }
  onActiveChanged: if (active) check.stop()

  Timer {
    id: check
    interval: g.tries ? 2500 : 350
    repeat: false
    onTriggered: g.verify()
  }

  function verify() {
    if (!wanted || active) return
    if (tries === 0) {
      tries = 1
      mapped = false
      Qt.callLater(function() { g.mapped = true; check.restart() })
      return
    }
    gaveUp()
  }
}
