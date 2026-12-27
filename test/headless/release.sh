#!/usr/bin/env bash
# Updates to a published release the way somebody with an older version
# would. process.sh gets its releases from a local server; here the answer of
# the API, the redirect to the file, the zip and its checksum are GitHub's.
#
# The released zip is installed with a lower version-name, so the code that
# runs is the released one. The login that installs the update is a second
# start of the shell on the same data directory. Isolated the way run.sh is.
#
# Usage: test/headless/release.sh <uuid> <tag>      (a tag like v0.3.0)
set -Eeuo pipefail
trap 'printf "release: stopped at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

uuid=$1
tag=$2
want=${tag#v}
# What the installed copy says it is: older than any release.
have=0.0.1
root=$(git rev-parse --show-toplevel)
repo=$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["url"].removeprefix("https://github.com/"))' \
  "$root/src/metadata.json")
asset=$uuid.shell-extension.zip
sandbox=$root/build/release
download=$sandbox/download
extensions=$sandbox/data/gnome-shell/extensions
staged=$sandbox/data/gnome-shell/extension-updates/$uuid

export XDG_CONFIG_HOME=$sandbox/config XDG_DATA_HOME=$sandbox/data XDG_CACHE_HOME=$sandbox/cache
export WAYLAND_DISPLAY=wayland-droptty-release GNOME_SHELL_SESSION_MODE=user
export LC_ALL=C.UTF-8 LANGUAGE=
unset DISPLAY XDG_SESSION_ID XDG_SESSION_TYPE

log=
fail() {
  printf 'release: FAIL %s\n' "$1" >&2
  if [[ -n "$log" ]]; then grep -iE "droptty|JS ERROR" "$log" | tail -15 >&2 || true; fi
  exit 1
}
step() { printf 'release: %s\n' "$1"; }
expect() { [[ "$2" == "$3" ]] || fail "$1: expected $3, got $2"; }

if [[ "${HEADLESS_INNER:-}" != 1 ]]; then
  rm -rf "$sandbox"
  mkdir -p "$sandbox"/{config/ghostty,cache} "$extensions/$uuid" "$download/unpacked"
  # Asked the way the extension asks: without a token.
  curl -fsS "https://api.github.com/repos/$repo/releases/latest" > "$download/latest.json"
  read -r latest url digest < <(python3 - "$download/latest.json" "$asset" <<'PY'
import json, sys
release = json.load(open(sys.argv[1]))
found = next((a for a in release.get('assets', []) if a['name'] == sys.argv[2]), {})
print(release.get('tag_name'), found.get('browser_download_url', '-'), found.get('digest', '-'))
PY
  )
  expect 'the latest release' "$latest" "$tag"
  [[ "$url" != - ]] || fail "the release has no $asset"
  curl -sS -o /dev/null -D "$download/headers" "$url"
  status=$(head -1 "$download/headers" | tr -d '\r')
  host=$(tr -d '\r' < "$download/headers" | awk 'tolower($1) == "location:" {print $2}' | sed -E 's#^(https://[^/]*)/.*#\1#')
  [[ -n "$host" ]] || fail "the file is not behind a redirect: $status"
  curl -fsSL -o "$download/$asset" "$url"
  expect 'the checksum GitHub gives' "$digest" "sha256:$(sha256sum "$download/$asset" | cut -d' ' -f1)"
  step "GitHub lists $tag with $url"
  step "the file answers $status to $host and matches ${digest:0:19}"
  unzip -q "$download/$asset" -d "$download/unpacked"
  grep -q "\"version-name\": \"$want\"" "$download/unpacked/metadata.json" || fail "the zip is not $want"
  cp -R "$download/unpacked/." "$extensions/$uuid/"
  sed -i "s/\"version-name\": \"[^\"]*\"/\"version-name\": \"$have\"/" "$extensions/$uuid/metadata.json"
  glib-compile-schemas "$extensions/$uuid/schemas"
  exec env HEADLESS_INNER=1 dbus-run-session -- "$0" "$uuid" "$tag"
fi

gsettings set org.gnome.shell welcome-dialog-last-shown-version \
  "$(gnome-shell --version | awk '{print $3}')"
gsettings set org.gnome.desktop.interface enable-hot-corners false

shell_pid=
gjs -m "$root/test/headless/fake-systemd.js" "$sandbox/scopes" > "$sandbox/systemd.log" 2>&1 &
systemd_pid=$!
trap 'kill $systemd_pid $shell_pid 2>/dev/null; wait $systemd_pid $shell_pid 2>/dev/null' EXIT
sleep 1

shell_call() {
  gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell --method "$@"
}
ext_call() {
  gdbus call --session --dest org.gnome.Shell \
    --object-path /org/gnome/Shell/Extensions/Droptty \
    --method "io.github.gnacho.Droptty.$1" >/dev/null
}
ev() {
  local out
  out=$(shell_call org.gnome.Shell.Eval "$1")
  [[ "$out" == "(true, "* ]] || { printf 'eval failed: %s\n' "$out" >&2; return 1; }
  python3 -c 'import ast,json,sys; print(json.loads(ast.literal_eval(sys.argv[1][7:-1])))' "$out"
}
ext_settings() {
  local op=$1
  shift
  GSETTINGS_SCHEMA_DIR=$extensions/$uuid/schemas \
    gsettings "$op" org.gnome.shell.extensions.droptty "$@"
}
start_shell() {
  log=$sandbox/$1
  gnome-shell --unsafe-mode --headless --wayland --no-x11 --virtual-monitor 1280x800 \
    --wayland-display "$WAYLAND_DISPLAY" > "$log" 2>&1 &
  shell_pid=$!
  for _ in $(seq 30); do
    sleep 1
    kill -0 $shell_pid 2>/dev/null || fail "shell exited during startup (see build/release/$1)"
    shell_call org.gnome.Shell.Extensions.ListExtensions >/dev/null 2>&1 && break
  done
  sleep 3
  ev 'Main.overview.hide(); "desktop"' >/dev/null
}

ext="Main.extensionManager.lookup('$uuid')"
updater="$ext.stateObj._updater"
window='global.get_window_actors().map(a=>a.meta_window).find(w=>w.get_gtk_application_id()==="io.github.gnacho.Droptty")'
# Title and body in one look: a notification without buttons is soon gone.
seen() { ev "(() => { const n = $updater._notification; return n ? n.title + '|' + n.body : 'nothing|'; })()"; }
said() { local all; all=$(seen); printf '%s\n' "${all%%|*}"; }
answer() {
  ev "(() => { const a = $updater._notification.actions.find(a => a.label === '$1'); a.activate(); return 'answered'; })()" >/dev/null
}
# Waits for a notification and prints its body.
wait_said() {
  local all got
  for _ in $(seq $(($2 * 2))); do
    all=$(seen)
    got=${all%%|*}
    if [[ "$got" == "$1" ]]; then
      printf '%s\n' "${all#*|}"
      return 0
    fi
    case $got in
      'The drop-down terminal was not updated' | 'Could not check for new versions')
        fail "waited for '$1', got '$got': ${all#*|}"
        ;;
    esac
    sleep 0.5
  done
  fail "waited $2 s for '$1', got '$got'"
}

start_shell shell-before.log
gnome-extensions enable "$uuid"
sleep 2
expect 'the version installed' "$(ev "$ext.metadata['version-name']")" "$have"
expect 'its state' "$(ev "String($ext.state)")" 1
expect 'whether GNOME installs updates' "$(ev 'String(Main.extensionManager.updatesSupported)')" true
expect 'where it asks' "$(ev "$updater._latest")" "https://api.github.com/repos/$repo/releases/latest"
step "GNOME Shell $(gnome-shell --version | awk '{print $3}') runs the released code as version $have"

expect 'the question about checking' "$(said)" 'Check for new versions of the drop-down terminal?'
answer 'Check daily'
sleep 1
expect 'the answer' "$(ext_settings get update-check)" true
[[ "$(ev "String($updater._timer)")" != 0 ]] || fail 'no check was scheduled'
# Nothing asks for this check: it comes a minute after the answer.
started=$(date +%s)
text=$(wait_said "Version $want of the drop-down terminal is out" 100)
expect 'what it says' "$text" "You have version $have. The new one loads the next time you log in."
expect 'what it offers' "$(ev "$updater._notification.actions.map(a => a.label).join()")" 'Update,What is new'
step "the daily check found $want by itself after $(($(date +%s) - started)) s"

answer 'Update'
text=$(wait_said "Version $want is ready" 90)
expect 'what it says' "$text" 'It loads the next time you log in.'
[[ -f "$staged/schemas/gschemas.compiled" ]] || fail 'the update has no compiled schema'
diff -r -q -x gschemas.compiled "$download/unpacked" "$staged" \
  || fail 'what waits for the login is not what the release holds'
grep -q "\"version-name\": \"$have\"" "$extensions/$uuid/metadata.json" \
  || fail 'the update replaced the files in use'
[[ -z "$(find "$XDG_DATA_HOME/gnome-shell" -maxdepth 1 -name 'droptty-*')" ]] \
  || fail 'the update left its work directory behind'
step "the download matched its checksum and $want waits for the next login"

# The login: the shell starts again on the same data.
kill $shell_pid
wait $shell_pid 2>/dev/null || true
rm -f "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY.lock"
sleep 2
start_shell shell-after.log
expect 'the version after the login' "$(ev "$ext.metadata['version-name']")" "$want"
expect 'its state after the login' "$(ev "String($ext.state)")" 1
[[ ! -e "$staged" ]] || fail 'the update is still waiting'
diff -r -q -x gschemas.compiled "$download/unpacked" "$extensions/$uuid" \
  || fail 'what GNOME installed is not what the release holds'
step "GNOME installed $want at the login and enabled it"

expect 'a second question' "$(said)" nothing
ext_call CheckForUpdates
text=$(wait_said 'The drop-down terminal is up to date' 30)
expect 'what it says' "$text" "Version $want"
step 'asked by hand, it finds nothing newer'

ext_call Show
for _ in $(seq 40); do
  [[ "$(ev "String($window?.get_compositor_private().visible ?? 'none')")" == true ]] && break
  sleep 0.25
done
expect 'the terminal' "$(ev "String($window?.get_compositor_private().visible ?? 'none')")" true
ext_call Hide
step 'the updated extension opens its terminal'

errors=$(grep -h -A3 -E 'JS ERROR|Gjs-CRITICAL|Shell-CRITICAL' "$sandbox"/shell-*.log || true)
if grep -qE "$uuid|Droptty" <<<"$errors"; then
  printf '%s\n' "$errors" >&2
  fail 'a shell log has errors from the extension'
fi
rm -rf "$XDG_RUNTIME_DIR/droptty/appearance-$WAYLAND_DISPLAY"*
step 'no extension errors in either shell log'
printf 'release: ok\n'
