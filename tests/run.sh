#!/usr/bin/env bash
# Hermetic checks for omarchy-linkpick routing. Runs a copy of the repo in a
# temporary HOME with stubbed launchers, so it never opens a real browser,
# never calls the real xdg-open, and never touches an installed Linkpick.
#
#   bash tests/run.sh

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

pass=0 fail=0
ok()  { echo "ok   - $1"; pass=$((pass + 1)); }
bad() { echo "FAIL - $1"; fail=$((fail + 1)); }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# Repo copy with /usr/bin/xdg-open pointed at a logging stub.
mkdir -p "$T/repo" "$T/stub" "$T/home" "$T/cwd"
cp -a "$ROOT/bin" "$ROOT/wrappers" "$ROOT/config" "$ROOT/share" "$ROOT/browser" "$ROOT/native-messaging-hosts" \
  "$ROOT/manifest.json" "$ROOT/BarWidget.qml" "$ROOT/Panel.qml" "$T/repo/"
sed -i "s#/usr/bin/xdg-open#$T/stub/real-xdg-open#g" "$T/repo/bin/omarchy-linkpick" "$T/repo/wrappers/xdg-open"

LOG="$T/log"
for name in real-xdg-open omarchy-launch-browser omarchy-launch-webapp fake-incognito-browser; do
  printf '#!/usr/bin/env bash\necho "%s $*" >>"%s"\n' "$name" "$LOG" >"$T/stub/$name"
done
cat >"$T/stub/omarchy-menu-select" <<STUB
#!/usr/bin/env bash
echo "menu \$1" >>"$LOG"
case "\$1" in
  "Open link") printf 'x\t-\t%s\n' "\${MENU_CHOICE:-browser}" ;;
  *) printf 'x\tJust once\tonce\n' ;;
esac
STUB
printf '#!/usr/bin/env bash\nexit 0\n' >"$T/stub/omarchy"
chmod +x "$T/stub/"*

export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_STATE_HOME="$T/home/.local/state" \
  XDG_DATA_HOME="$T/home/.local/share" XDG_CACHE_HOME="$T/home/.cache"
export PATH="$T/stub:$PATH"

# install/uninstall write and rm -rf under these. A session that exports one we
# forgot to override would point them at the real home, so refuse to run.
for var in HOME XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME XDG_CACHE_HOME; do
  case "${!var}" in
    "$T"/*|"$T") ;;
    *) echo "refusing to run: $var=${!var} is outside the test directory" >&2; exit 1 ;;
  esac
done
unset OMARCHY_LINKPICK_WRAP
LP="$T/repo/bin/omarchy-linkpick"
HIST="$XDG_STATE_HOME/omarchy-linkpick/history.json"
mkdir -p "$HOME/.local/bin"
ln -s "$LP" "$HOME/.local/bin/omarchy-linkpick"

reset() {
  rm -rf "$XDG_CONFIG_HOME/omarchy-linkpick" "$XDG_STATE_HOME/omarchy-linkpick"
  : >"$LOG"
  "$LP" status >/dev/null
}
lp() { (cd "$T/cwd" && "$LP" "$@") >/dev/null 2>&1; }
hist_has() { [[ -f $HIST ]] && grep -q -- "$1" "$HIST"; }

echo "# 1. Private opens are not recorded (#1)"
reset
MENU_CHOICE=browser-private lp open 'https://example.com/private-path'
check "private browser launched with --private" "grep -q 'omarchy-launch-browser --private https://example.com/private-path' '$LOG'"
check "private open not in history.json" "! hist_has private-path"
reset
MENU_CHOICE=browser lp open 'https://example.com/normal-path'
check "normal open still recorded" "hist_has normal-path"
reset
"$LP" always example.org incog >/dev/null
tmp=$(mktemp); jq '.handlers += [{"id":"incog","name":"Incog","command":["fake-incognito-browser","--incognito","{url}"]}]' \
  "$XDG_CONFIG_HOME/omarchy-linkpick/config.json" >"$tmp" && mv "$tmp" "$XDG_CONFIG_HOME/omarchy-linkpick/config.json"
lp open 'https://example.org/incog-path'
check "--incognito handler launched" "grep -q 'fake-incognito-browser --incognito https://example.org/incog-path' '$LOG'"
check "--incognito open not in history.json" "! hist_has incog-path"

echo "# 2. Existing local files stay files (#2)"
touch "$T/cwd/notes.md" "$T/cwd/report.pdf"
reset
(cd "$T/cwd" && "$T/repo/wrappers/xdg-open" notes.md) >/dev/null 2>&1
check "wrapper sends existing notes.md to real xdg-open" "grep -qx 'real-xdg-open notes.md' '$LOG'"
check "wrapper did not open a browser for notes.md" "! grep -q 'launch-browser' '$LOG'"
reset
"$LP" disable >/dev/null; : >"$LOG"
lp open report.pdf
check "interception off: report.pdf goes to real xdg-open" "grep -qx 'real-xdg-open report.pdf' '$LOG'"
check "interception off: no https://report.pdf" "! grep -q 'https://report.pdf' '$LOG'"
: >"$LOG"
(cd "$T/cwd" && "$T/repo/wrappers/xdg-open" example.net) >/dev/null 2>&1
check "non-existent example.net still routed as https" "grep -qx 'omarchy-launch-browser https://example.net' '$LOG'"

echo "# 3. Explicit always=ask beats preferred (#3)"
reset
"$LP" set-ask off >/dev/null
"$LP" preferred example.com browser >/dev/null
"$LP" always example.com ask >/dev/null
: >"$LOG"
MENU_CHOICE=browser lp open 'https://example.com/ask-path'
check "chooser shown despite preferred handler" "grep -qx 'menu Open link' '$LOG'"
reset
"$LP" set-ask off >/dev/null
"$LP" preferred example.com browser >/dev/null
: >"$LOG"
lp open 'https://example.com/pref-path'
check "preferred alone still opens without chooser" "grep -qx 'omarchy-launch-browser https://example.com/pref-path' '$LOG' && ! grep -q '^menu' '$LOG'"

echo "# 4. Omarchy notice kept (#4)"
check "omarchy-cmd-default-browser keeps the Omarchy copyright and MIT notice" \
  "grep -q '^# Copyright (c) David Heinemeier Hansson' '$ROOT/wrappers/omarchy-cmd-default-browser' && grep -q 'The above copyright notice and this permission notice shall be' '$ROOT/wrappers/omarchy-cmd-default-browser'"

echo "# 5. mimeapps.list install and restore (#5)"
chrome_mime() {
  cat >"$1" <<'MIME'
[Default Applications]
x-scheme-handler/http=google-chrome.desktop
x-scheme-handler/https=google-chrome.desktop
MIME
}
https_in_default() {
  awk '
    /^\[Default Applications\]/ {s=1; next}
    /^\[/ {s=0}
    s && /^x-scheme-handler\/https=omarchy-linkpick.desktop$/ {def=1}
    /^\[Added Associations\]/ {added=1}
    added && /^x-scheme-handler\/https=/ {wrong=1}
    END { exit (def && !wrong) ? 0 : 1 }
  ' "$1"
}

reset
mkdir -p "$HOME/.config"
chrome_mime "$HOME/.config/hyprland-mimeapps.list"
chrome_mime "$HOME/.config/mimeapps.list"
"$LP" install >/dev/null
check "fresh install rewrites hyprland-mimeapps.list from google-chrome.desktop" \
  "grep -qx 'x-scheme-handler/https=omarchy-linkpick.desktop' '$HOME/.config/hyprland-mimeapps.list'"
check "fresh install rewrites mimeapps.list from google-chrome.desktop" \
  "grep -qx 'x-scheme-handler/https=omarchy-linkpick.desktop' '$HOME/.config/mimeapps.list' && grep -qx 'x-scheme-handler/http=omarchy-linkpick.desktop' '$HOME/.config/mimeapps.list'"

"$LP" uninstall >/dev/null
check "uninstall restores mimeapps.list to google-chrome.desktop" \
  "grep -qx 'x-scheme-handler/https=google-chrome.desktop' '$HOME/.config/mimeapps.list' && grep -qx 'x-scheme-handler/http=google-chrome.desktop' '$HOME/.config/mimeapps.list'"
check "uninstall restores hyprland-mimeapps.list to omarchy-browser.desktop" \
  "grep -qx 'x-scheme-handler/https=omarchy-browser.desktop' '$HOME/.config/hyprland-mimeapps.list'"

reset
mkdir -p "$HOME/.config"
cat >"$HOME/.config/mimeapps.list" <<'MIME'
[Default Applications]
text/plain=nvim.desktop

[Added Associations]
text/plain=code.desktop
MIME
"$LP" install >/dev/null
check "http(s) lines go into [Default Applications] when [Added Associations] is last" \
  "https_in_default '$HOME/.config/mimeapps.list'"

echo "# 6. Setup state for the bar panel's one-click setup"
setup_of() { "$LP" status | jq -r .setup; }
reset
"$LP" uninstall --keep-plugin >/dev/null
check "status reports setup=missing before install" "[[ \$(setup_of) == missing ]]"
check "status reports path_ok as a boolean" "[[ \$(\"$LP\" status | jq -r '.path_ok | type') == boolean ]]"
"$LP" install >/dev/null
check "status reports setup=ok after install" "[[ \$(setup_of) == ok ]]"
echo '# changed' >>"$T/repo/wrappers/xdg-open"
check "status reports setup=outdated when a plugin file changed" "[[ \$(setup_of) == outdated ]]"
"$LP" install >/dev/null
check "re-running install clears outdated" "[[ \$(setup_of) == ok ]]"
chrome_mime "$HOME/.config/mimeapps.list"
check "status reports setup=missing when a browser takes back mimeapps.list" "[[ \$(setup_of) == missing ]]"
"$LP" install >/dev/null
sed -i '/^x-scheme-handler\/http=/d' "$HOME/.config/hyprland-mimeapps.list"
check "status reports setup=missing when the http line is gone" "[[ \$(setup_of) == missing ]]"
"$LP" install >/dev/null
check "re-running install restores setup=ok" "[[ \$(setup_of) == ok ]]"
PLUGIN_PATH="$XDG_CONFIG_HOME/omarchy/plugins/io.github.phiberr.linkpick"
"$LP" uninstall --keep-plugin >/dev/null
check "uninstall --keep-plugin leaves the plugin directory" "[[ -f '$PLUGIN_PATH/manifest.json' ]]"
check "uninstall --keep-plugin removes the desktop entry" "[[ ! -e '$HOME/.local/share/applications/omarchy-linkpick.desktop' ]]"
check "status reports setup=missing after uninstall --keep-plugin" "[[ \$(setup_of) == missing ]]"
"$LP" install >/dev/null
"$LP" uninstall >/dev/null
check "plain uninstall still removes the plugin directory" "[[ ! -e '$PLUGIN_PATH' ]]"
check "uninstall rejects unknown flags" "! \"$LP\" uninstall --bogus >/dev/null 2>&1"

echo "# 7. Foreign wrappers in ~/.local/bin survive install and uninstall"
XO="$HOME/.local/bin/xdg-open" DB="$HOME/.local/bin/omarchy-cmd-default-browser"
DISP="$XDG_STATE_HOME/omarchy-linkpick/displaced"
reset
"$LP" uninstall --keep-plugin >/dev/null 2>&1
rm -rf "$DISP"
printf '#!/bin/sh\n# my own xdg-open\n' >"$XO"
printf '#!/bin/sh\n# my own default browser\n' >"$DB"
chmod +x "$XO" "$DB"
"$LP" install >/dev/null 2>&1
check "install saves a foreign xdg-open" "grep -q 'my own xdg-open' '$DISP/xdg-open'"
check "install saves a foreign omarchy-cmd-default-browser" "grep -q 'my own default browser' '$DISP/omarchy-cmd-default-browser'"
check "install still puts Linkpick's xdg-open in place" "grep -q linkpick '$XO'"
"$LP" install >/dev/null 2>&1
check "re-running install keeps the saved original" "grep -q 'my own xdg-open' '$DISP/xdg-open'"
"$LP" uninstall --keep-plugin >/dev/null 2>&1
check "uninstall restores the original xdg-open" "grep -q 'my own xdg-open' '$XO' && [[ -x '$XO' ]]"
check "uninstall restores the original omarchy-cmd-default-browser" "grep -q 'my own default browser' '$DB'"
check "uninstall clears the saved copy once restored" "[[ ! -e '$DISP/xdg-open' ]]"

reset
"$LP" uninstall --keep-plugin >/dev/null 2>&1
rm -rf "$DISP" "$XO"
printf '#!/bin/sh\n# original before setup\n' >"$XO"
"$LP" install >/dev/null 2>&1
printf '#!/bin/sh\n# installed after setup\n' >"$XO"
"$LP" uninstall --keep-plugin >/dev/null 2>&1
check "uninstall leaves a wrapper installed after setup alone" "grep -q 'installed after setup' '$XO'"
check "uninstall keeps the earlier original saved when it cannot restore it" "grep -q 'original before setup' '$DISP/xdg-open'"

reset
"$LP" uninstall --keep-plugin >/dev/null 2>&1
rm -rf "$DISP" "$XO" "$DB"
"$LP" install >/dev/null 2>&1
"$LP" uninstall --keep-plugin >/dev/null 2>&1
check "with nothing there before, uninstall removes Linkpick's wrappers" "[[ ! -e '$XO' && ! -e '$DB' ]]"

# Ownership is by exact content, not by name: a user script that calls
# omarchy-linkpick is still the user's.
reset
"$LP" uninstall --keep-plugin >/dev/null 2>&1
rm -rf "$DISP" "$XO" "$DB"
printf '#!/bin/sh\n# mine: try omarchy-linkpick, then firefox\nexec omarchy-linkpick open "$@"\n' >"$XO"
chmod +x "$XO"
"$LP" install >/dev/null 2>&1
check "install saves a foreign script that mentions Linkpick" "grep -q 'mine: try omarchy-linkpick' '$DISP/xdg-open'"
check "and puts Linkpick's exact wrapper in its place" "cmp -s '$XO' '$T/repo/wrappers/xdg-open'"
"$LP" uninstall --keep-plugin >/dev/null 2>&1
check "uninstall restores that script" "grep -q 'mine: try omarchy-linkpick' '$XO'"

for w in "$ROOT"/wrappers/*; do
  sum=$(sha256sum "$w" | cut -d' ' -f1)
  check "the helper recognises the shipped $(basename "$w")" "grep -q '$sum' '$ROOT/bin/omarchy-linkpick'"
done

# A second setup over a different foreign file: uninstall restores the newest,
# and the older saved copy is moved aside, not lost.
reset
"$LP" uninstall --keep-plugin >/dev/null 2>&1
rm -rf "$DISP" "$XO" "$DB"
printf '#!/bin/sh\n# first original\n' >"$XO"
"$LP" install >/dev/null 2>&1
printf '#!/bin/sh\n# second original\n' >"$XO"
"$LP" install >/dev/null 2>&1
check "a second setup saves the newer foreign file" "grep -q 'second original' '$DISP/xdg-open'"
check "and moves the earlier saved copy aside" "grep -lq 'first original' '$DISP'/xdg-open.*"
"$LP" uninstall --keep-plugin >/dev/null 2>&1
check "uninstall restores the file from just before the last setup" "grep -q 'second original' '$XO'"
check "the earlier saved copy is kept" "grep -lq 'first original' '$DISP'/xdg-open.*"

echo "# $pass passed, $fail failed"
(( fail == 0 ))
