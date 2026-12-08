import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "io.github.phiberr.linkpick"
  ipcTarget: "io.github.phiberr.linkpick"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null

  property bool enabledFlag: true
  property bool askByDefault: true
  property bool stripTracking: true
  property string summary: ""

  // Setup state from `omarchy-linkpick status`: "missing", "outdated", "ok",
  // or "" when the status could not be read.
  property string setupState: ""
  property bool pathOk: true
  // "install" or "uninstall" while that runs, else "".
  property string busy: ""
  // Result of the last setup action, shown under the card or the controls.
  property string notice: ""
  property bool noticeIsError: false
  // "Undo setup" takes a second click to confirm.
  property bool confirmUndo: false

  readonly property bool needsSetup: setupState === "missing" || setupState === "outdated"
  readonly property bool showSetupCard: needsSetup || busy === "install"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  // The helper bundled with this plugin, by absolute path: before setup it is
  // not in ~/.local/bin, and ~/.local/bin is not on the shell's PATH until the
  // next login.
  readonly property string helper: decodeURIComponent(Qt.resolvedUrl("bin/omarchy-linkpick").toString().replace(/^file:\/\//, ""))

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  function runHelper(args) {
    helperProc.command = [root.helper].concat(args)
    helperProc.running = true
  }

  function runSetup(action) {
    if (setupProc.running) return
    root.busy = action
    root.notice = ""
    root.noticeIsError = false
    root.confirmUndo = false
    setupProc.command = action === "install"
      ? [root.helper, "install"]
      : [root.helper, "uninstall", "--keep-plugin"]
    setupProc.running = true
  }

  // Last non-empty line of a command's error output, bounded for display.
  function lastLine(text) {
    const lines = String(text || "").split("\n").filter(function(line) { return line.trim() !== "" })
    const line = lines.length ? lines[lines.length - 1].trim() : ""
    return line.length > 200 ? line.slice(0, 200) + "…" : line
  }

  onOpenedChanged: {
    if (opened) refresh()
    else confirmUndo = false
  }

  implicitWidth: 1
  implicitHeight: 1

  Process {
    id: statusProc
    command: [root.helper, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          const data = JSON.parse(text || "{}")
          root.enabledFlag = data.enabled === true
          root.askByDefault = data.ask_by_default === true
          root.stripTracking = data.strip_tracking === true
          root.setupState = typeof data.setup === "string" ? data.setup : ""
          root.pathOk = data.path_ok !== false
          const always = data.always || {}
          const preferred = data.preferred || {}
          root.summary = Object.keys(always).length + " always · " + Object.keys(preferred).length + " preferred"
          if (root.hostWidget && "intercepting" in root.hostWidget)
            root.hostWidget.intercepting = root.enabledFlag
          if (root.hostWidget && "setupState" in root.hostWidget)
            root.hostWidget.setupState = root.setupState
        } catch (e) {
          root.summary = "status unavailable"
        }
      }
    }
  }

  Process {
    id: helperProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.refresh()
    }
  }

  Process {
    id: setupProc
    stderr: StdioCollector { id: setupErr; waitForEnd: true }
    onExited: function(exitCode, exitStatus) {
      const action = root.busy
      root.busy = ""
      if (exitCode === 0) {
        root.noticeIsError = false
        root.notice = action === "install"
          ? "Link handling is on. Restart Chrome and any web apps so they load the Linkpick extension."
          : "Link handling is off and your previous browser defaults are restored. Restart Chrome to drop the extension."
      } else {
        root.noticeIsError = true
        const detail = root.lastLine(setupErr.text)
        root.notice = (action === "install" ? "Setup failed" : "Undo failed")
          + (detail !== "" ? ": " + detail : ". Run Doctor for details.")
      }
      root.refresh()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(640))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()

      Column {
        id: column
        width: parent.width
        spacing: Style.space(10)

        Text {
          textFormat: Text.PlainText
          text: "Linkpick"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.heading
          font.bold: true
          width: parent.width
        }

        Text {
          textFormat: Text.PlainText
          visible: !root.showSetupCard
          text: root.summary
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          width: parent.width
          wrapMode: Text.Wrap
        }

        // ---- One-click setup. Shown until link handling is wired up, and
        //      again when a plugin update brought newer helper files.
        Column {
          id: setupCard
          visible: root.showSetupCard
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: root.setupState === "outdated" ? "Update link handling" : "Finish setting up Linkpick"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            width: parent.width
            wrapMode: Text.Wrap
          }

          Text {
            textFormat: Text.PlainText
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
            width: parent.width
            text: root.setupState === "outdated"
              ? "This version of Linkpick brought newer helper files. Updating copies them into place; your rules and settings stay as they are."
              : "To show the chooser when a link opens, Linkpick needs to become your link handler. Setup will:"
          }

          Text {
            textFormat: Text.PlainText
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
            visible: root.setupState !== "outdated"
            width: parent.width
            leftPadding: Style.space(12)
            color: root.dim
            text: "• Set Linkpick as the handler for http and https links"
          }

          Text {
            textFormat: Text.PlainText
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
            visible: root.setupState !== "outdated"
            width: parent.width
            leftPadding: Style.space(12)
            color: root.dim
            text: "• Add xdg-open and default-browser wrappers to ~/.local/bin (saving any you already have), and put that folder first on your PATH"
          }

          Text {
            textFormat: Text.PlainText
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
            visible: root.setupState !== "outdated"
            width: parent.width
            leftPadding: Style.space(12)
            color: root.dim
            text: "• Load the Linkpick extension in Chromium and Chrome, so links in web app windows reach it too"
          }

          Text {
            textFormat: Text.PlainText
            font.family: root.fontFamily
            wrapMode: Text.Wrap
            visible: root.setupState !== "outdated"
            width: parent.width
            color: root.dim
            font.pixelSize: Style.font.caption
            text: "Your current browser defaults are saved, and you can undo everything from this panel."
          }

          Button {
            width: parent.width
            text: root.busy === "install" ? "Setting up…"
              : (root.setupState === "outdated" ? "Update link handling" : "Set up link handling")
            foreground: root.foreground
            fontFamily: root.fontFamily
            bordered: true
            selected: true
            enabled: root.busy === ""
            onClicked: root.runSetup("install")
          }

          Button {
            width: parent.width
            text: "Not now"
            foreground: root.foreground
            fontFamily: root.fontFamily
            enabled: root.busy === ""
            onClicked: root.close()
          }
        }

        Text {
          textFormat: Text.PlainText
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          wrapMode: Text.Wrap
          visible: root.notice !== ""
          width: parent.width
          text: root.notice
          color: root.noticeIsError ? Commons.Color.urgent : root.foreground
        }

        Text {
          textFormat: Text.PlainText
          font.family: root.fontFamily
          wrapMode: Text.Wrap
          visible: !root.showSetupCard && root.setupState === "ok" && !root.pathOk
          width: parent.width
          color: root.dim
          font.pixelSize: Style.font.caption
          text: "Log out and back in once so apps that call xdg-open go through Linkpick too."
        }

        // ---- Everyday controls, once set up.
        Column {
          visible: !root.showSetupCard
          width: parent.width
          spacing: Style.space(10)

          Toggle {
            width: parent.width
            label: "Intercept links"
            description: "Ask or apply host rules instead of always using the browser"
            checked: root.enabledFlag
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.runHelper([root.enabledFlag ? "disable" : "enable"])
          }

          Toggle {
            width: parent.width
            label: "Ask when unsure"
            description: "Chooser lists Chrome profiles; then Just once / Always / Prefer"
            checked: root.askByDefault
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.runHelper(["set-ask", root.askByDefault ? "off" : "on"])
          }

          Toggle {
            width: parent.width
            label: "Strip tracking"
            description: "Remove utm_*, fbclid, gclid and similar query params"
            checked: root.stripTracking
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.runHelper(["set-strip", root.stripTracking ? "off" : "on"])
          }

          PanelSeparator {
            foreground: root.foreground
            width: parent.width
          }

          Button {
            width: parent.width
            text: "Open clipboard URL"
            foreground: root.foreground
            fontFamily: root.fontFamily
            bordered: true
            onClicked: {
              root.runHelper(["clipboard"])
              root.close()
            }
          }

          Button {
            width: parent.width
            text: "Edit rules in terminal"
            foreground: root.foreground
            fontFamily: root.fontFamily
            bordered: true
            onClicked: {
              // The helper path goes in as $1, never spliced into the script.
              Quickshell.execDetached([
                "omarchy-launch-terminal",
                "bash", "-lc",
                "lp=\"$1\"; \"$lp\" status; echo; \"$lp\" handlers; echo; echo 'Examples:'; echo '  omarchy-linkpick always youtube.com youtube'; echo '  omarchy-linkpick preferred github.com browser'; echo '  omarchy-linkpick always example.com clear'; echo; exec bash",
                "bash", root.helper
              ])
              root.close()
            }
          }

          Button {
            width: parent.width
            text: "Doctor"
            foreground: root.foreground
            fontFamily: root.fontFamily
            bordered: true
            onClicked: {
              Quickshell.execDetached([
                "omarchy-launch-terminal",
                "bash", "-lc",
                "\"$1\" doctor; echo; read -n1 -s -p 'Press any key'",
                "bash", root.helper
              ])
              root.close()
            }
          }

          Button {
            visible: root.setupState === "ok"
            width: parent.width
            text: root.busy === "uninstall" ? "Undoing…"
              : (root.confirmUndo ? "Click again to undo setup" : "Undo setup")
            foreground: root.confirmUndo ? Commons.Color.urgent : root.foreground
            fontFamily: root.fontFamily
            enabled: root.busy === ""
            onClicked: {
              if (root.confirmUndo) root.runSetup("uninstall")
              else root.confirmUndo = true
            }
          }
        }
      }
    }
  }
}
