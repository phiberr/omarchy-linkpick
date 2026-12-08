import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "io.github.phiberr.linkpick"

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  // Not "enabled": that is Item.enabled, and setting it false would stop the
  // icon taking clicks whenever interception is off.
  property bool intercepting: true

  // "missing" until link handling is wired up, "outdated" after a plugin
  // update changed the helper files, "ok" otherwise ("" before the first
  // status read). The icon asks for attention until setup is done.
  property string setupState: ""
  readonly property bool needsSetup: setupState === "missing" || setupState === "outdated"

  // The helper bundled with this plugin. Called by absolute path because
  // ~/.local/bin/omarchy-linkpick only exists after setup, and is not on the
  // shell's PATH until the next login.
  readonly property string helper: decodeURIComponent(Qt.resolvedUrl("bin/omarchy-linkpick").toString().replace(/^file:\/\//, ""))

  // On a left/right bar the button takes the bar's thickness and stacks along
  // its height, so the open-panel mark runs along the vertical axis there and
  // is sized to the icon, not the whole slot.
  readonly property real indicatorExtent: Math.max(Style.space(10), Math.round(Style.bar.iconSlot * 0.55))
  readonly property real openPanelIndicatorWidth: root.vertical ? 0 : indicatorExtent
  readonly property real openPanelIndicatorHeight: root.vertical ? indicatorExtent : 0

  // Forwarded so the bar can switch between neighbouring panels in the same
  // section (Bar.requestPopout prefers closeForPopoutSwitch over close).
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function togglePanel() { if (panelLoader.item) panelLoader.item.toggle() }

  function injectPanel() {
    const target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  function refreshStatus() {
    if (!statusProc.running) statusProc.running = true
  }

  Component.onCompleted: root.refreshStatus()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Process {
    id: statusProc
    command: [root.helper, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          const data = JSON.parse(text || "{}")
          root.intercepting = data.enabled === true
          root.setupState = typeof data.setup === "string" ? data.setup : ""
        } catch (e) {}
      }
    }
  }

  Timer {
    interval: 10000
    running: true
    repeat: true
    onTriggered: root.refreshStatus()
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  IpcHandler {
    target: "io.github.phiberr.linkpick"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function refresh(): void { root.refreshStatus() }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰌹"
    tooltipText: root.needsSetup ? "Linkpick: click to finish setup"
      : (root.intercepting ? "Linkpick (on)" : "Linkpick (off)")
    active: root.opened || root.needsSetup
    onPressed: function(mouseButton) { root.togglePanel() }
  }
}
