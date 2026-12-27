#!/usr/bin/env bash
# Second integration check, for what happens around the Ghostty process:
# other extensions coming and going, launches that fail or stall, and where
# the terminal is kept with two monitors. Isolated the way run.sh is.
#
# Usage: test/headless/process.sh <zip> <uuid>
set -Eeuo pipefail
trap 'printf "process: stopped at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

zip=$(realpath "$1")
uuid=$2
root=$(git rev-parse --show-toplevel)
sandbox=$root/build/process
extensions=$sandbox/data/gnome-shell/extensions
other=other@harness

export XDG_CONFIG_HOME=$sandbox/config XDG_DATA_HOME=$sandbox/data XDG_CACHE_HOME=$sandbox/cache
export WAYLAND_DISPLAY=wayland-ghostty-process GNOME_SHELL_SESSION_MODE=user
export LC_ALL=C.UTF-8 LANGUAGE=
unset DISPLAY XDG_SESSION_ID XDG_SESSION_TYPE

if [[ "${HEADLESS_INNER:-}" != 1 ]]; then
  rm -rf "$sandbox"
  mkdir -p "$sandbox"/{config/ghostty,cache,bin} "$extensions/$uuid" "$extensions/$other"
  unzip -q -o "$zip" -d "$extensions/$uuid"
  glib-compile-schemas "$extensions/$uuid/schemas"
  printf '{"uuid":"%s","name":"Other","description":"Other","shell-version":["50","51"]}\n' \
    "$other" > "$extensions/$other/metadata.json"
  printf 'export default class {\n    enable() {}\n    disable() {}\n}\n' > "$extensions/$other/extension.js"
  # Stands before the real tool so a launch can be made to wait for it.
  cat > "$sandbox/bin/gresource" <<SH
#!/bin/sh
[ -e "$sandbox/slow" ] && sleep "\$(cat "$sandbox/slow")"
exec $(command -v gresource) "\$@"
SH
  chmod +x "$sandbox/bin/gresource"
  exec env HEADLESS_INNER=1 PATH="$sandbox/bin:$PATH" dbus-run-session -- "$0" "$zip" "$uuid"
fi

gsettings set org.gnome.shell welcome-dialog-last-shown-version \
  "$(gnome-shell --version | awk '{print $3}')"
gsettings set org.gnome.desktop.interface enable-hot-corners false

gjs -m "$root/test/headless/fake-systemd.js" "$sandbox/scopes" > "$sandbox/systemd.log" 2>&1 &
systemd_pid=$!
sleep 1
gnome-shell --unsafe-mode --headless --wayland --no-x11 \
  --virtual-monitor 1280x800 --virtual-monitor 1280x800 \
  --wayland-display "$WAYLAND_DISPLAY" > "$sandbox/shell.log" 2>&1 &
shell_pid=$!
trap 'kill $systemd_pid $shell_pid 2>/dev/null; wait $systemd_pid $shell_pid 2>/dev/null' EXIT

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
old_settings() {
  local op=$1
  shift
  GSETTINGS_SCHEMA_DIR=$extensions/$uuid/schemas \
    gsettings "$op" org.gnome.shell.extensions.ghostty-quick-terminal "$@"
}
fail() {
  printf 'process: FAIL %s\n' "$1" >&2
  grep -iE "droptty|JS ERROR" "$sandbox/shell.log" | tail -15 >&2
  exit 1
}
step() { printf 'process: %s\n' "$1"; }
expect() { [[ "$2" == "$3" ]] || fail "$1: expected $3, got $2"; }
relaunch() {
  gnome-extensions disable "$uuid"
  sleep 1
  gnome-extensions enable "$uuid"
  sleep 1
}

window='global.get_window_actors().map(a=>a.meta_window).find(w=>w.get_gtk_application_id()==="io.github.gnacho.Droptty")'
terminal_pid() { ev "String($window?.get_pid() ?? '')"; }
shown() { ev "String($window?.get_compositor_private().visible ?? 'none')"; }
wait_shown() {
  for _ in $(seq 40); do
    [[ "$(shown)" == true ]] && return 0
    sleep 0.25
  done
  return 1
}
now_ms() { echo $(($(date +%s%N) / 1000000)); }
key() {
  ev "(() => { const t = () => imports.gi.GLib.get_monotonic_time(); const {KeyState} = imports.gi.Clutter; for (const k of [$1]) globalThis.kbd.notify_keyval(t(), k, KeyState.PRESSED); for (const k of [$1].reverse()) globalThis.kbd.notify_keyval(t(), k, KeyState.RELEASED); return 'pressed'; })()" >/dev/null
  sleep 1
}
pointer_to() {
  ev "globalThis.ptr.notify_absolute_motion(imports.gi.GLib.get_monotonic_time(), $1, 600); 'moved'" >/dev/null
  sleep 0.5
}

for _ in $(seq 30); do
  sleep 1
  kill -0 $shell_pid 2>/dev/null || fail 'shell exited during startup (see build/process/shell.log)'
  shell_call org.gnome.Shell.Extensions.ListExtensions >/dev/null 2>&1 && break
done
sleep 2
ev 'Main.overview.hide(); "desktop"' >/dev/null
ev '(() => { const seat = global.stage.get_context().get_backend().get_default_seat(); const T = imports.gi.Clutter.InputDeviceType; globalThis.kbd = seat.create_virtual_device(T.KEYBOARD_DEVICE); globalThis.ptr = seat.create_virtual_device(T.POINTER_DEVICE); return "devices"; })()' >/dev/null
expect 'monitors' "$(ev 'String(global.display.get_n_monitors())')" 2
step 'shell is up with two monitors'

# What 0.2.5 saved under the old name is copied over the first time, the
# shortcuts to the names they have now, and left where it was.
old_settings set size-inc "['<Control><Alt>g']"
old_settings set size 55
gnome-extensions enable "$other"
sleep 1
gnome-extensions enable "$uuid"
sleep 2
expect 'the carried over shortcut' "$(ext_settings get droptty-size-inc)" "['<Control><Alt>g']"
expect 'the carried over size' "$(ext_settings get size)" 55
expect 'the old settings' "$(old_settings get size-inc)" "['<Control><Alt>g']"
old_settings set size 66
ext_settings reset droptty-size-inc
ext_settings reset size
relaunch
expect 'a second look at the old settings' "$(ext_settings get size)" 80
old_settings reset size-inc
old_settings reset size
grep -q 'was refused' "$sandbox/shell.log" && fail 'a shortcut name was refused on a clean start'
step 'settings from 0.2.5 are carried over'

ext_call Show
wait_shown || fail 'the terminal did not open'
sleep 1
pid=$(terminal_pid)
grep -q "^app-gnome-.*\.scope $pid\$" "$sandbox/scopes" \
  || fail "no scope was asked for $pid: $(cat "$sandbox/scopes" 2>/dev/null)"
step 'the terminal gets a scope of its own'

# The extension starts Ghostty asking for a scope per tab, so that a program
# killed for memory takes its own tab and leaves the others. The stand-in
# only writes the request down. What systemd does with it was measured by
# hand and is in decision record 0013.
tab_scoped() {
  local tab
  while read -r tab; do
    [[ "$(ps -o ppid= -p "$tab" 2>/dev/null | tr -d ' ')" == "$1" ]] && return 0
  done < <(sed -n -E 's/^app-ghostty-surface-transient-([0-9]+)\.scope \1$/\1/p' "$sandbox/scopes" 2>/dev/null)
  return 1
}
for _ in $(seq 20); do
  tab_scoped "$pid" && break
  sleep 0.25
done
tab_scoped "$pid" \
  || fail "no scope was asked for the program in the terminal: $(cat "$sandbox/scopes" 2>/dev/null)"
step 'the program in it gets a scope of its own too'

# The shell disables whatever was enabled after the extension being turned
# off, and enables it again.
child=$(pgrep -P "$pid" | head -1)
gnome-extensions disable "$other"
sleep 2
expect 'the terminal' "$(terminal_pid)" "$pid"
kill -0 "$child" 2>/dev/null || fail 'the shell in the terminal ended with another extension'
expect 'the open terminal' "$(shown)" true
ext_call Hide
sleep 1
gnome-extensions enable "$other"
gnome-extensions disable "$uuid"
sleep 2
if kill -0 "$pid" 2>/dev/null; then fail 'disabling the extension itself left the terminal running'; fi
gnome-extensions enable "$uuid"
sleep 1
ext_call Show
wait_shown || fail 'the terminal did not open again'
sleep 1
pid=$(terminal_pid)
ext_call Hide
sleep 1
gnome-extensions disable "$other"
sleep 2
expect 'the hidden terminal' "$(terminal_pid)" "$pid"
expect 'the hidden terminal' "$(shown)" false
ext_call Show
wait_shown || fail 'the kept terminal did not come back'
expect 'the terminal after showing it' "$(terminal_pid)" "$pid"
step 'another extension being disabled leaves the terminal alone'

# Opened while the config is still being read, which ends in a reload signal
# Ghostty is not ready for.
for wait in 0 0.05 0.1 0 0.05 0.1 0 0.05 0.1; do
  gnome-extensions disable "$uuid"
  sleep 1
  gnome-extensions enable "$uuid"
  for _ in $(seq 50); do
    ext_call Show 2>/dev/null && break
  done
  sleep "$wait"
  wait_shown || fail "the terminal died when opened with the extension (reload after $wait)"
  sleep 0.5
  [[ -n "$(terminal_pid)" ]] || fail 'the terminal died after its window opened'
done
step 'a terminal opened right after enabling survives'

pointer_to 300
ext_settings set monitor pointer
sleep 1
expect 'the monitor under the pointer' "$(ev "String($window.get_monitor())")" 0
pointer_to 1800
ext_settings set size 60
sleep 1
expect 'the monitor after a resize' "$(ev "String($window.get_monitor())")" 0
# GSettings can report a key as changed when it was not.
ev "(() => { Main.extensionManager.lookup('$uuid').stateObj._settings.emit('changed::monitor', 'monitor'); return 'emitted'; })()" >/dev/null
sleep 1
expect 'the monitor after a change that was none' "$(ev "String($window.get_monitor())")" 0
ext_call Hide
sleep 1
ext_call Show
sleep 1
expect 'the monitor when shown again' "$(ev "String($window.get_monitor())")" 1
ext_settings reset monitor
ext_settings reset size
sleep 1
expect 'the monitor after a reset' "$(ev "String($window.get_monitor())")" 0
# A change that is one still picks, and the pointer is on the second monitor.
ext_settings set monitor pointer
sleep 1
expect 'the monitor after the setting changed' "$(ev "String($window.get_monitor())")" 1
ext_settings reset monitor
sleep 1
step 'the monitor is picked when the terminal is shown'

# A window that calls itself the preferences, opened while a stand-in holds
# the bus name of the application that shows the real ones. The extension
# takes that process for the application then, and nothing else tells the
# two windows apart.
cat > "$sandbox/host.js" <<'JS'
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
Gio.bus_own_name(Gio.BusType.SESSION, 'org.gnome.Shell.Extensions',
    Gio.BusNameOwnerFlags.NONE, null, null, null);
new GLib.MainLoop(null, false).run();
JS
gjs -m "$sandbox/host.js" > /dev/null 2>&1 &
host_pid=$!
host="Main.extensionManager.lookup('$uuid').stateObj._prefsWindow._hostPid"
for _ in $(seq 120); do
  [[ "$(ev "String($host)")" == "$host_pid" ]] && break
  sleep 0.25
done
expect 'the process taken for the preferences' "$(ev "String($host)")" "$host_pid"
cat > "$sandbox/lookalike.js" <<'JS'
import GLib from 'gi://GLib';
import Gtk from 'gi://Gtk?version=4.0';
GLib.set_prgname('org.gnome.Shell.Extensions');
Gtk.init();
new Gtk.Window({title: 'Droptty', default_width: 300, default_height: 200}).present();
new GLib.MainLoop(null, false).run();
JS
gjs -m "$sandbox/lookalike.js" > /dev/null 2>&1 &
lookalike_pid=$!
lookalike="global.get_window_actors().map(a=>a.meta_window).find(w=>w.get_wm_class()==='org.gnome.Shell.Extensions')"
# The window is listed before it is mapped, and the extension decides when
# it is mapped. Read before that, it would not be above whatever came next.
# Once it is mapped the extension has decided.
mapped="String($lookalike?.get_compositor_private().visible ?? 'none')"
for _ in $(seq 120); do
  [[ "$(ev "$mapped")" == true ]] && break
  sleep 0.25
done
expect 'the lookalike on the screen' "$(ev "$mapped")" true
state=$(ev "(() => { const w = $lookalike; return w ? [w.above, w.get_title()].join(' ') : 'no window'; })()")
# Without the stand-in the window would be set aside for having no process
# to compare with, and the step would pass for that.
host_then=$(ev "String($host)")
kill $lookalike_pid $host_pid
expect 'the process taken for the preferences when the window was read' "$host_then" "$host_pid"
expect 'the lookalike above the terminal' "$state" 'false Droptty'
sleep 1
step 'a window dressed as the preferences gets no special treatment'

ext_call Show
sleep 1
ext_settings set droptty-opacity-dec "['<Control><Alt>o']"
sleep 1
key 'imports.gi.Clutter.KEY_Control_L, imports.gi.Clutter.KEY_Alt_L, imports.gi.Clutter.KEY_o'
expect 'the opacity' "$(printf %.2f "$(ext_settings get opacity)")" 0.95
expect 'the opacity override' "$(ext_settings get override-opacity)" true
key 'imports.gi.Clutter.KEY_Control_L, imports.gi.Clutter.KEY_Alt_L, imports.gi.Clutter.KEY_o'
expect 'the opacity' "$(printf %.2f "$(ext_settings get opacity)")" 0.90
grep -q 'background-opacity = 0.9' "$XDG_RUNTIME_DIR/droptty/appearance-$WAYLAND_DISPLAY.conf" \
  || fail 'the opacity did not reach the config'
key 'imports.gi.Clutter.KEY_Escape'
expect 'the terminal after Escape, unset' "$(shown)" true
ext_settings set droptty-hide "['Escape']"
sleep 1
key 'imports.gi.Clutter.KEY_Escape'
expect 'the terminal after Escape' "$(shown)" false
ext_settings reset droptty-hide
step 'opacity and Escape shortcuts work in the focused terminal'

# Read part way through, slowly enough to be sure of where it is.
ext_call Show
sleep 1
ext_settings set hide-animation 2000
ext_settings set hide-style fade
sleep 0.5
ext_call Hide
sleep 0.7
state=$(ev "(() => { const a = $window.get_compositor_private(); return [a.translation_y === 0, a.opacity < 255 && a.opacity > 0].join(' '); })()")
expect 'a fade part way through' "$state" 'true true'
# Turned round half way, it goes on from there.
ext_call Show
sleep 1
expect 'the terminal shown while hiding' "$(ev "(() => { const a = $window.get_compositor_private(); return [a.visible, a.translation_y, a.opacity].join(' '); })()")" 'true 0 255'
ext_settings reset hide-style
ext_call Hide
sleep 0.7
state=$(ev "(() => { const a = $window.get_compositor_private(); return [a.translation_y < 0, a.opacity].join(' '); })()")
expect 'a slide part way through' "$state" 'true 255'
sleep 2
expect 'the terminal after sliding' "$(shown)" false
ext_settings reset hide-animation
step 'hiding has its own duration and style'

# Someone else holding a name must neither break ours nor lose theirs.
bind="(() => String(Main.wm.addKeybinding('droptty-size-dec', Main.extensionManager.lookup('$uuid').stateObj._settings, imports.gi.Meta.KeyBindingFlags.NONE, imports.gi.Shell.ActionMode.NORMAL, () => {})))()"
[[ "$(ev "$bind")" != 0 ]] || fail 'the harness could not take the shortcut name'
ext_call Show
sleep 1
grep -q 'droptty-size-dec was refused' "$sandbox/shell.log" || fail 'a refused name was not reported'
ext_call Hide
sleep 1
expect "the other extension's shortcut" "$(ev "$bind")" 0
ev "Main.wm.removeKeybinding('droptty-size-dec'); 'removed'" >/dev/null
step 'a shortcut name taken by someone else is reported and left alone'

# Restarted so the interface file has to be read again, slowly this time.
echo 1 > "$sandbox/slow"
relaunch
ext_call Show
start=$(now_ms)
ev 'String(1)' >/dev/null
took=$(($(now_ms) - start))
((took < 500)) || fail "the shell was held for $took ms by the launch"
# Pressed again before there is anything to show.
ext_call Toggle
wait_shown || fail 'the terminal did not open after a slow start'
expect 'terminals after an impatient toggle' "$(ev "String(global.get_window_actors().filter(a=>a.meta_window.get_gtk_application_id()==='io.github.gnacho.Droptty').length)")" 1
echo 60 > "$sandbox/slow"
relaunch
ext_call Show
wait_shown || fail 'a tool that hangs kept the terminal from opening'
echo 3 > "$sandbox/slow"
relaunch
before=$(pgrep -c -P $shell_pid -f 'class=io.github.gnacho.Droptty' || true)
ext_call Show
sleep 0.5
gnome-extensions disable "$uuid"
sleep 4
expect 'terminals launched by a disabled extension' "$(pgrep -c -P $shell_pid -f 'class=io.github.gnacho.Droptty' || true)" "$before"
# Another extension turned off before there is a process to keep.
gnome-extensions enable "$other"
gnome-extensions enable "$uuid"
sleep 1
ext_call Show
sleep 0.5
gnome-extensions disable "$other"
wait_shown || fail 'a launch was lost to another extension being disabled'
rm "$sandbox/slow"
step 'a slow or stuck launch neither holds the shell nor outlives the extension'

notice() { ev "(() => { const n = Main.messageTray.getSources().flatMap(s=>s.notifications).filter(n=>n.title==='Ghostty did not start'); const body = n.at(-1)?.body ?? 'none'; n.forEach(x=>x.destroy()); return body; })()"; }
relaunch
ext_settings set ghostty-command /nonexistent/ghostty
sleep 0.5
ext_call Show
sleep 1
[[ "$(notice)" == *'/nonexistent/ghostty'* ]] || fail 'a missing Ghostty was not notified'
ext_settings set ghostty-command "$(command -v false)"
sleep 0.5
ext_call Show
sleep 1
[[ "$(notice)" == *'before its window opened'* ]] || fail 'a Ghostty that ends at once was not notified'
if grep -q "stays in the shell's systemd unit" "$sandbox/shell.log"; then
  fail 'a Ghostty that ended at once was blamed on its scope'
fi
ext_settings reset ghostty-command
sleep 0.5
ext_call Show
wait_shown || fail 'the terminal did not recover from a failed launch'
expect 'notices after a good launch' "$(notice)" none
step 'a failed launch is notified and recovers'

# Updates, with a local server standing in for GitHub.
updater="Main.extensionManager.lookup('$uuid').stateObj._updater"
said() { ev "String($updater._notification?.title ?? 'nothing')"; }
answer() {
  ev "(() => { const a = $updater._notification.actions.find(a => a.label === '$1'); a.activate(); return 'answered'; })()" >/dev/null
  sleep 2
}
staged=$XDG_DATA_HOME/gnome-shell/extension-updates/$uuid
github=$sandbox/github
mkdir -p "$github/release"
cp -r "$extensions/$uuid" "$github/release/$uuid"
sed -i 's/"version-name": "[^"]*"/"version-name": "99.0.0"/' "$github/release/$uuid/metadata.json"
pack_update() {
  python3 -c 'import shutil,sys; shutil.make_archive(sys.argv[1], "zip", sys.argv[2])' \
    "$github/release/$uuid.shell-extension" "$github/release/$uuid"
  sum=$(sha256sum "$github/release/$uuid.shell-extension.zip" | cut -d' ' -f1)
}
pack_update
python3 -u -m http.server --bind 127.0.0.1 --directory "$github" 0 > "$sandbox/github.log" 2>&1 &
server_pid=$!
# A cache on another filesystem than the extensions, as a home with a
# partition of its own for it has, or one kept in memory.
far=
if [[ -w /dev/shm && "$(stat -c %d /dev/shm)" != "$(stat -c %d "$XDG_DATA_HOME")" ]]; then
  far=$(mktemp -d /dev/shm/droptty-process.XXXXXX)
fi
trap 'kill $server_pid $systemd_pid $shell_pid 2>/dev/null; wait $server_pid $systemd_pid $shell_pid 2>/dev/null; [[ -z "$far" ]] || rm -rf "$far"' EXIT
sleep 1
github_url=http://127.0.0.1:$(sed -n 's/.* port \([0-9]*\).*/\1/p' "$sandbox/github.log" | head -1)
publish() {
  printf '{"tag_name":"v%s","assets":[{"name":"%s","digest":"sha256:%s","browser_download_url":"%s"}]}' \
    "$1" "$uuid.shell-extension.zip" "$2" "$github_url/release/$uuid.shell-extension.zip" > "$github/latest"
}
use_github() {
  relaunch
  ev "(() => { const u = $updater; u._latest = '$github_url/latest'; u._downloads = '$github_url/release/'; return 'set'; })()" >/dev/null
}
use_github
expect 'the question about checking' "$(said)" 'Check for new versions of the drop-down terminal?'
expect 'checking before the answer' "$(ev "String($updater._timer)")" 0
# GSettings can report a key as changed when it was not.
ev "(() => { Main.extensionManager.lookup('$uuid').stateObj._settings.emit('changed::update-check', 'update-check'); return 'emitted'; })()" >/dev/null
expect 'the question after a change that was none' "$(said)" 'Check for new versions of the drop-down terminal?'
expect 'the answer after a change that was none' "$(ext_settings get update-check-asked)" false
answer 'No'
expect 'checking after a no' "$(ext_settings get update-check)" false
use_github
expect 'the question after an answer' "$(said)" nothing
ext_settings reset update-check-asked
use_github
ext_settings set update-check true
sleep 1
expect 'the question after using the switch' "$(said)" nothing
expect 'the switch as an answer' "$(ext_settings get update-check-asked)" true
[[ "$(ev "String($updater._timer)")" != 0 ]] || fail 'the daily check was not scheduled'
publish 0.0.1 "$sum"
ext_call CheckForUpdates
sleep 2
expect 'the answer to an old release' "$(said)" 'The drop-down terminal is up to date'
printf '{"tag_name":"v99.0.0","assets":[]}' > "$github/latest"
ext_call CheckForUpdates
sleep 2
expect 'a release without its files' "$(ev "$updater._notification.actions.map(a => a.label).join()")" 'What is new'
publish 99.0.0 "${sum//[0-9]/0}"
ext_call CheckForUpdates
sleep 2
expect 'the new release' "$(said)" 'Version 99.0.0 of the drop-down terminal is out'
# As Ubuntu comes: GNOME allows updates and finds no application that manages
# extensions, so it installs none.
ev "Object.defineProperty(Main.extensionManager, 'updatesSupported', {get: () => false, configurable: true}); 'gone'" >/dev/null
ext_call CheckForUpdates
sleep 2
expect 'the offer without an extensions application' \
  "$(ev "$updater._notification.actions.map(a => a.label).join()")" 'What is new'
[[ "$(ev "$updater._notification.body")" == *'Install the GNOME Extensions app'* ]] \
  || fail 'the notification does not say what updating takes'
# Where installing is not allowed, no application would change it.
ev "global.settings.set_boolean('allow-extension-installation', false); 'forbidden'" >/dev/null
ext_call CheckForUpdates
sleep 2
body=$(ev "$updater._notification.body")
[[ "$body" == 'You have version '* && "$body" != *'Extensions app'* ]] \
  || fail "where installing is not allowed the notification says: $body"
ev "global.settings.reset('allow-extension-installation'); 'allowed'" >/dev/null
expect 'installing allowed again' \
  "$(ev "String(global.settings.get_boolean('allow-extension-installation'))")" true
ev "delete Main.extensionManager.updatesSupported; 'back'" >/dev/null
expect 'the getter of the shell back' \
  "$(ev "String(Object.hasOwn(Main.extensionManager, 'updatesSupported'))")" false
ext_call CheckForUpdates
sleep 2
if [[ "$(ev 'String(Main.extensionManager.updatesSupported)')" == true ]]; then
  answer 'Update'
  expect 'a download that does not match' "$(said)" 'The drop-down terminal was not updated'
  [[ ! -e "$staged" ]] || fail 'a download that does not match was kept'
  expect 'a failed update' "$(ext_settings get update-dismissed)" "''"
  sed -i 's/"51"/"1"/' "$github/release/$uuid/metadata.json"
  sed -i 's/"50",*/"2",/' "$github/release/$uuid/metadata.json"
  pack_update
  publish 99.0.0 "$sum"
  ext_call CheckForUpdates
  sleep 2
  answer 'Update'
  expect 'an update for another GNOME' "$(said)" 'The drop-down terminal was not updated'
  [[ ! -e "$staged" ]] || fail 'an update GNOME would not load was kept'
  cp "$extensions/$uuid/metadata.json" "$github/release/$uuid/metadata.json"
  sed -i 's/"version-name": "[^"]*"/"version-name": "99.0.0"/' "$github/release/$uuid/metadata.json"
  pack_update
  publish 99.0.0 "$sum"
  ext_call CheckForUpdates
  sleep 2
  # GNOME's installer unpacks in the cache and cannot move the result to
  # another filesystem, so the shell is given a cache on one. What it starts
  # from here on inherits it.
  if [[ -n "$far" ]]; then
    ev "imports.gi.GLib.setenv('XDG_CACHE_HOME', '$far', true); 'far'" >/dev/null
  else
    step 'skipped the cache on another filesystem, /dev/shm is not one'
  fi
  answer 'Update'
  expect 'the update' "$(said)" 'Version 99.0.0 is ready'
  ev "imports.gi.GLib.setenv('XDG_CACHE_HOME', '$XDG_CACHE_HOME', true); 'near'" >/dev/null
  [[ -f "$staged/schemas/gschemas.compiled" ]] || fail 'the update has no compiled schema'
  grep -q '99.0.0' "$staged/metadata.json" || fail 'the update is not where GNOME looks for it'
  grep -q '99.0.0' "$extensions/$uuid/metadata.json" && fail 'the update replaced the files in use'
  [[ -z "$(find "$XDG_DATA_HOME/gnome-shell" -maxdepth 1 -name 'droptty-*')" ]] \
    || fail 'the update left its work directory behind'
  # With gvfs installed, GIO tells a daemon of every file a program moves, and
  # the daemon keeps a file of its own in the data directory of that program.
  # In the work directory that file can arrive while the directory is being
  # removed, and then the directory stays. A daemon that was told still has
  # the file open, removed or not.
  held=$(grep -s -l -F "$(realpath "$XDG_DATA_HOME")/gnome-shell/droptty-" /proc/[0-9]*/maps || true)
  [[ -z "$held" ]] || fail "the update had a file made in its work directory, held by $(cat "${held%%/maps*}/comm")"
  # What the shell does before loading extensions at the next login.
  ev 'Main.extensionManager._installExtensionUpdates(); "installed"' >/dev/null
  grep -q '99.0.0' "$extensions/$uuid/metadata.json" || fail 'GNOME did not install the update'

  # A cancelled update can leave its work directory: the tool is killed and
  # the directory removed, and something the tool started writes into it
  # after that. The tool here is a script that is slow and starts a child of
  # its own to write after it is killed.
  sed -i 's/"version-name": "[^"]*"/"version-name": "99.2.0"/' "$github/release/$uuid/metadata.json"
  pack_update
  publish 99.2.0 "$sum"
  ext_call CheckForUpdates
  sleep 2
  expect 'the newer release' "$(said)" 'Version 99.2.0 of the drop-down terminal is out'
  mkdir -p "$sandbox/slowtool"
  cat > "$sandbox/slowtool/gnome-extensions" <<SH
#!/bin/sh
: > "$sandbox/slow-started"
(
  for _ in \$(seq 60); do
    [ -e "$sandbox/late-go" ] && break
    sleep 0.25
  done
  mkdir -p "\$XDG_DATA_HOME/late"
  : > "\$XDG_DATA_HOME/late/file"
) &
sleep 60
SH
  chmod +x "$sandbox/slowtool/gnome-extensions"
  shell_path=$(ev "String(imports.gi.GLib.getenv('PATH'))")
  ev "imports.gi.GLib.setenv('PATH', '$sandbox/slowtool:' + '$shell_path', true); 'slow'" >/dev/null
  answer 'Update'
  for _ in $(seq 40); do
    [[ -e "$sandbox/slow-started" ]] && break
    sleep 0.25
  done
  [[ -e "$sandbox/slow-started" ]] || fail 'the update did not reach the tool'
  gnome-extensions disable "$uuid"
  # Wait for the extension to remove the work directory, then let the child
  # write into it, as something the tool started can do after it is killed.
  for _ in $(seq 40); do
    [[ -n "$(find "$XDG_DATA_HOME/gnome-shell" -maxdepth 1 -name 'droptty-*')" ]] || break
    sleep 0.25
  done
  [[ -z "$(find "$XDG_DATA_HOME/gnome-shell" -maxdepth 1 -name 'droptty-*')" ]] \
    || fail 'the cancelled update kept its work directory'
  : > "$sandbox/late-go"
  for _ in $(seq 40); do
    [[ -n "$(find "$XDG_DATA_HOME/gnome-shell" -maxdepth 3 -path '*/droptty-*/late/file')" ]] && break
    sleep 0.25
  done
  [[ -n "$(find "$XDG_DATA_HOME/gnome-shell" -maxdepth 3 -path '*/droptty-*/late/file')" ]] \
    || fail 'the cancelled update was expected to leave its late file here'
  ev "imports.gi.GLib.setenv('PATH', '$shell_path', true); 'back'" >/dev/null
  gnome-extensions enable "$uuid"
  sleep 2
  [[ -z "$(find "$XDG_DATA_HOME/gnome-shell" -maxdepth 1 -name 'droptty-*')" ]] \
    || fail 'a cancelled update kept its work directory after enabling again'
  ev "(() => { const u = $updater; u._latest = '$github_url/latest'; u._downloads = '$github_url/release/'; return 'set'; })()" >/dev/null
  step 'a cancelled update leaves no work directory behind for long'
else
  step 'skipped installing an update, GNOME has no extensions application here'
fi
kill $server_pid
ext_call CheckForUpdates
sleep 2
expect 'the answer without a connection' "$(said)" 'Could not check for new versions'
# Closing an announcement, unlike answering it, is what silences it.
ev "(() => { const u = $updater; u._announce({version: '99.1.0', url: 'x', sha256: 'x'}, false); u._notification.destroy(); return 'closed'; })()" >/dev/null
sleep 0.5
expect 'a closed announcement' "$(ext_settings get update-dismissed)" "'99.1.0'"
step 'a new version is announced, checked and left for the next login'

errors=$(grep -A3 -E 'JS ERROR|Gjs-CRITICAL|Shell-CRITICAL' "$sandbox/shell.log" || true)
if grep -qE "$uuid|Droptty" <<<"$errors"; then
  printf '%s\n' "$errors" >&2
  fail 'shell log has errors from the extension'
fi
if grep -q 'mapped_inhibit_count' "$sandbox/shell.log"; then fail 'unbalanced mapped inhibit'; fi
rm -rf "$XDG_RUNTIME_DIR/droptty/appearance-$WAYLAND_DISPLAY"*
step 'no extension errors in the shell log'
printf 'process: ok\n'
