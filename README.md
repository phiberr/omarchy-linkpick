# Linkpick

**Every link, opened in the right place.**

Linkpick is a link chooser for [Omarchy](https://omarchy.org). Out of the box,
every link you click goes to the same browser: a YouTube link from Discord, a
work doc from the terminal, a GitHub link inside a Chrome app window. Linkpick
asks where it should go instead, and learns your answer.

- **Open each link where it belongs.** Send it to a web app (YouTube, X,
  Discord, WhatsApp), your browser, a private window, any Chrome profile, or
  copy it.
- **Teach it once.** Choose *Just once*, or *Always* / *Prefer* for that site
  and it opens there without asking from then on (an *Always* rule wins when
  both match). Rules cover subdomains too.
- **Catches links from everywhere.** `xdg-open`, Electron apps, portal
  callers, and cross-site clicks inside Chrome `--app` / PWA windows.
- **Cleaner URLs.** Expands common short links and strips `utm_*`, `fbclid`,
  `gclid` and similar trackers before opening.
- **One click away.** A bar icon toggles interception, asking, and tracker
  stripping, and opens the URL on your clipboard.
- **Private stays private.** Links opened in a private window are never
  written to history.

Linkpick is an independent Omarchy tool inspired by LinkSheet for Android
(https://github.com/LinkSheet/LinkSheet). It is not affiliated with it.

Plugin ID: `io.github.phiberr.linkpick`

## Screenshots

The chooser:

![Linkpick chooser](preview.png)

The settings panel:

![Linkpick settings](settings.png)

## Install

```bash
omarchy plugin add https://github.com/phiberr/omarchy-linkpick.git --enable
omarchy bar move io.github.phiberr.linkpick --section right
```

`omarchy plugin add` warns that plugins run unsandboxed inside the long-lived
Omarchy shell, then clones this repo into
`~/.config/omarchy/plugins/io.github.phiberr.linkpick/`. Omarchy runs no
install hook, so link handling is not touched yet.

### Finish setup from the bar

Until link handling is set up, the Linkpick bar icon shows in the urgent
color. Click it: the panel lists what setup changes, with a **Set up link
handling** button. Nothing changes until you click it. Then restart
Chromium/Chrome (and any `--app` / PWA windows such as X or YouTube) so the
extension loads, and log out and back in once so the `xdg-open` wrapper
takes effect.

After an `omarchy plugin update` that brings newer helper files, the icon
asks again and the panel offers **Update link handling**. **Undo setup** at
the bottom of the panel reverses everything below and keeps the plugin on
the bar.

### What setup changes

Setup changes only files in your home directory and needs no root access. It will:

- Install wrappers at `~/.local/bin/xdg-open` and
  `~/.local/bin/omarchy-cmd-default-browser` (shadowing the system
  `xdg-open` and Omarchy's default-browser helper). If you already have a
  file at either path that is not one of Linkpick's own wrappers (checked by
  exact content, not by name), it is moved to
  `~/.local/state/omarchy-linkpick/displaced/` first, and uninstall puts it
  back. A copy saved by an earlier setup is kept there with a timestamp, never
  overwritten
- Install `~/.local/bin/omarchy-linkpick` and the native messaging host
- Install a user desktop entry and point both `hyprland-mimeapps.list` and
  `mimeapps.list` at `omarchy-linkpick.desktop` for `http` and `https`
  (Electron apps that scrub `XDG_CURRENT_DESKTOP` only read the generic list)
- Prepend `~/.local/bin` to `PATH` via
  `~/.config/environment.d/99-omarchy-linkpick.conf` (takes effect after
  a logout/login)
- Copy the unpacked Chromium extension into
  `~/.local/share/omarchy-linkpick/extension` and append it to
  `--load-extension` in `chromium-flags.conf` and `chrome-flags.conf`
- Write native-messaging host manifests under your Chromium, Chrome, Brave,
  and Edge config directories
- If `~/.config/omarchy-linkpick/config.json` does not exist and a previous
  LinkSheet config is at `~/.config/omarchy-linksheet/config.json`, copy it
  (and any history under `~/.local/state/omarchy-linksheet/`) into the new
  paths. The originals are never deleted
- Otherwise leave an existing Linkpick config alone, or install the default
  handlers if neither config exists

To run setup from a terminal instead of the panel:

```bash
~/.config/omarchy/plugins/io.github.phiberr.linkpick/bin/omarchy-linkpick install
```

Until you log out and back in, `/usr/bin/xdg-open` still comes first on
`PATH`; apps that resolve links through the mime defaults already reach
Linkpick. To test right away:

```bash
~/.local/bin/xdg-open 'https://example.com'
# or
omarchy-linkpick open 'https://youtube.com/watch?v=dQw4w9WgXcQ'
```

If you are developing from a checkout that is not already the plugin
directory, you can run `bin/omarchy-linkpick install` from that checkout.
It copies only `manifest.json`, `BarWidget.qml`, and `Panel.qml` into the
plugin directory and will not delete an existing git checkout.

## Dependencies

These are part of a normal Omarchy install; Linkpick does not install or
remove system packages.

- Omarchy (Hyprland / Quickshell), including `omarchy-menu-select`,
  `omarchy-launch-browser`, and `omarchy-launch-webapp`
- Bash, Python 3 (stdlib only), and `jq`
- `xdg-open`, `xdg-settings`, and `xdg-mime`
- Optional: Chromium or Google Chrome, for profile handlers and app-window
  interception

## Commands

```bash
omarchy-linkpick open <url>
omarchy-linkpick clipboard
omarchy-linkpick enable | disable
omarchy-linkpick set-ask on|off
omarchy-linkpick set-strip on|off
omarchy-linkpick always <host> <handler|ask|clear>
omarchy-linkpick preferred <host> <handler|ask|clear>
omarchy-linkpick handlers          # includes Chrome profiles
omarchy-linkpick status
omarchy-linkpick doctor
omarchy-linkpick install
omarchy-linkpick uninstall [--keep-plugin]
```

User config (not in this repository): `~/.config/omarchy-linkpick/config.json`

## Chooser

1. Pick where to open (webapps, Browser, each Chrome profile, Copy URL).
2. Pick persistence:
   - **Just once**
   - **Always open in … for host**
   - **Prefer … for host**

Chrome profiles are discovered from `~/.config/google-chrome/Local State`
(ids like `chrome:Default`, `chrome:Profile 1`).

The bar icon uses the normal foreground color and only highlights while
the settings panel is open. The tooltip still shows whether Linkpick is
on or off.

## How it works

1. `~/.local/bin/xdg-open` wraps `/usr/bin/xdg-open` and hands `http(s)` to
   the helper.
2. `hyprland-mimeapps.list` and `mimeapps.list` also point `http(s)` at
   `omarchy-linkpick.desktop` for portal callers and Electron apps that
   resolve schemes without a desktop-specific mime list.
3. `~/.local/bin/omarchy-cmd-default-browser` skips Linkpick (and
   `omarchy-browser`) so webapps still launch in Chrome/Brave/etc.
4. A Chromium/Chrome extension (loaded via `chromium-flags.conf` /
   `chrome-flags.conf`) intercepts cross-host link clicks inside `--app` /
   PWA windows and sends them to Linkpick through a native messaging host.
5. The helper expands common short URLs, strips tracking params, checks
   `always` / `preferred` host maps, then either opens a handler or shows
   `omarchy-menu-select`.
6. Handlers call `omarchy-launch-browser` / `omarchy-launch-webapp` /
   `google-chrome-stable --profile-directory=…` directly (no recursion).

Rules and privacy:

- An explicit `always <host> ask` rule always shows the chooser, even if a
  `preferred` handler matches the same host.
- Opens with a private handler (the default **Private browser**, any handler
  with `"private": true`, or a command using `--private`, `--incognito` or
  `--private-window`) are not written to
  `~/.local/state/omarchy-linkpick/history.json`.
- A schemeless argument that exists as a local path (for example
  `notes.md` or `report.pdf`) is passed to the real `xdg-open` as a file and
  is never turned into an `https://` URL.

## Tests

```bash
bash tests/run.sh
```

The tests run a copy of the scripts in a temporary `HOME` with stubbed
launchers. They do not open a browser, call the real `xdg-open`, or touch an
installed Linkpick.

## Changelog

### 0.4.2

- A file in `~/.local/bin` counts as Linkpick's wrapper only if it is exactly
  one Linkpick has shipped. Before, any script that mentioned Linkpick (one
  that calls `omarchy-linkpick`, say) was treated as Linkpick's, so setup
  replaced it without saving it and uninstall deleted it.
- Running setup again over a different file no longer leaves it in a copy
  uninstall never restores: uninstall puts back the file from just before the
  last setup, and older saved copies stay in `displaced/` with a timestamp.

### 0.4.1

- Setup no longer overwrites an existing `~/.local/bin/xdg-open` or
  `omarchy-cmd-default-browser` that is not Linkpick's: it is saved under
  `~/.local/state/omarchy-linkpick/displaced/` and restored on uninstall.
  Uninstall removes a wrapper only while it is still Linkpick's, so one
  installed after setup is left alone.
- README: describe setup without naming a privilege tool, which the
  marketplace security baseline matched as a privilege request.

### 0.4.0

- Omarchy 4.5 / 4.6+ (Qt 6.12): the settings panel uses `Commons.Color`, so
  Qt's own `Color` type no longer breaks its fallback color.
- The bar icon keeps taking clicks while interception is off (its state
  property no longer shadows `Item.enabled`).
- Left/right bars: the open-panel mark follows the icon along the bar, and
  the panel joins the bar's panel switching.
- One-click setup: until link handling is wired up, the bar icon asks for
  attention and the panel lists what setup changes, with a **Set up link
  handling** button. It offers **Update link handling** when a plugin update
  brings newer helper files, and **Undo setup** to reverse it.
- `status` reports `setup` (`missing`, `outdated`, `ok`) and `path_ok`;
  `doctor` prints the setup state.
- `uninstall --keep-plugin` restores link handling but leaves the plugin
  directory, so the panel can undo setup without removing itself.
- Rewritten marketplace description and README introduction.

### 0.3.2

- `install` also points `mimeapps.list` http(s) at Linkpick so Electron apps
  that resolve schemes without `XDG_CURRENT_DESKTOP` (for example Grok Bot)
  no longer bypass the chooser via `google-chrome.desktop` (#5).
- Missing http(s) lines are inserted under `[Default Applications]`, not
  appended after `[Added Associations]`.
- `uninstall` restores the previous `mimeapps.list` handlers recorded at
  install (for example `google-chrome.desktop`), or `omarchy-browser.desktop`
  if none were recorded. `hyprland-mimeapps.list` still returns to
  `omarchy-browser.desktop`.

### 0.3.1

- Private browser opens are no longer recorded in history (#1).
- Existing local files whose names look like domains stay local files (#2).
- An explicit host `ask` rule now wins over a preferred handler (#3).
- `wrappers/omarchy-cmd-default-browser` keeps Omarchy's original copyright
  and MIT notice (#4).

## Uninstall

This removes the wrappers, helper, desktop entry, extension, native host,
PATH drop-in, and the plugin directory. It restores `http` / `https` in
`hyprland-mimeapps.list` to `omarchy-browser.desktop`. For `mimeapps.list`,
it restores the handlers recorded at install (for example
`google-chrome.desktop`), or `omarchy-browser.desktop` if none were
recorded. It leaves your `~/.config/omarchy-linkpick/config.json` and click
history in place, and does not delete a previous LinkSheet config or history
if those still exist under the old paths.

**Undo setup** in the bar panel runs `uninstall --keep-plugin`: the same
restore, but the plugin stays installed and on the bar.

```bash
omarchy-linkpick uninstall
```

If the helper is already gone, run uninstall from the plugin checkout
before it is deleted:

```bash
~/.config/omarchy/plugins/io.github.phiberr.linkpick/bin/omarchy-linkpick uninstall
```

Restart Chromium/Chrome so the extension unloads. Log out and back in if
you want the PATH change fully reversed.

## License

[MIT](LICENSE) © 2026 phiberr

`wrappers/omarchy-cmd-default-browser` is adapted from Omarchy
(https://github.com/basecamp/omarchy) and keeps Omarchy's copyright and MIT
notice in the file header.
