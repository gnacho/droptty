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
    --object-path /org/gnome/Shell/Extensions/GhosttyQuickTerminal \
    --method "is.abn.GhosttyQuickTerminal.$1" >/dev/null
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
    gsettings "$op" org.gnome.shell.extensions.ghostty-quick-terminal "$@"
}
fail() {
  printf 'process: FAIL %s\n' "$1" >&2
  grep -iE 'ghostty quick|abn.is|JS ERROR' "$sandbox/shell.log" | tail -15 >&2
  exit 1
}
step() { printf 'process: %s\n' "$1"; }
expect() { [[ "$2" == "$3" ]] || fail "$1: expected $3, got $2"; }

window='global.get_window_actors().map(a=>a.meta_window).find(w=>w.get_gtk_application_id()==="is.abn.GhosttyQuickTerminal")'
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

# An older version can still be loaded when this one is installed over it.
expect 'the default under the old name' "$(ext_settings get toggle)" "['<Control>Escape']"
# A shortcut set under the name used up to 0.2.5 is carried over.
ext_settings set size-inc "['<Control><Alt>g']"
gnome-extensions enable "$other"
sleep 1
gnome-extensions enable "$uuid"
sleep 2
expect 'the carried over shortcut' "$(ext_settings get quick-terminal-size-inc)" "['<Control><Alt>g']"
expect 'the old name' "$(ext_settings get size-inc)" "['<Control>Down']"
ext_settings reset quick-terminal-size-inc
grep -q 'was refused' "$sandbox/shell.log" && fail 'a shortcut name was refused on a clean start'
step 'shortcuts from 0.2.5 are carried over'

ext_call Show
wait_shown || fail 'the terminal did not open'
sleep 1
pid=$(terminal_pid)
grep -q "^app-gnome-.*\.scope $pid\$" "$sandbox/scopes" \
  || fail "no scope was asked for $pid: $(cat "$sandbox/scopes" 2>/dev/null)"
step 'the terminal gets a scope of its own'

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
ext_call Hide
sleep 1
ext_call Show
sleep 1
expect 'the monitor when shown again' "$(ev "String($window.get_monitor())")" 1
ext_settings reset monitor
ext_settings reset size
sleep 1
step 'the monitor is picked when the terminal is shown'

# A window that calls itself the preferences.
cat > "$sandbox/lookalike.js" <<'JS'
import GLib from 'gi://GLib';
import Gtk from 'gi://Gtk?version=4.0';
GLib.set_prgname('org.gnome.Shell.Extensions');
Gtk.init();
new Gtk.Window({title: 'Ghostty Quick Terminal', default_width: 300, default_height: 200}).present();
new GLib.MainLoop(null, false).run();
JS
gjs -m "$sandbox/lookalike.js" > /dev/null 2>&1 &
lookalike_pid=$!
sleep 3
state=$(ev "(() => { const w = global.get_window_actors().map(a=>a.meta_window).find(w=>w.get_wm_class()==='org.gnome.Shell.Extensions'); return w ? [w.above, w.get_title()].join(' ') : 'no window'; })()")
kill $lookalike_pid
expect 'the lookalike above the terminal' "$state" 'false Ghostty Quick Terminal'
sleep 1
step 'a window dressed as the preferences gets no special treatment'

ext_call Show
sleep 1
ext_settings set quick-terminal-opacity-dec "['<Control><Alt>o']"
sleep 1
key 'imports.gi.Clutter.KEY_Control_L, imports.gi.Clutter.KEY_Alt_L, imports.gi.Clutter.KEY_o'
expect 'the opacity' "$(printf %.2f "$(ext_settings get opacity)")" 0.95
expect 'the opacity override' "$(ext_settings get override-opacity)" true
key 'imports.gi.Clutter.KEY_Control_L, imports.gi.Clutter.KEY_Alt_L, imports.gi.Clutter.KEY_o'
expect 'the opacity' "$(printf %.2f "$(ext_settings get opacity)")" 0.90
grep -q 'background-opacity = 0.9' "$XDG_RUNTIME_DIR/ghostty-quick-terminal/appearance-$WAYLAND_DISPLAY.conf" \
  || fail 'the opacity did not reach the config'
key 'imports.gi.Clutter.KEY_Escape'
expect 'the terminal after Escape, unset' "$(shown)" true
ext_settings set quick-terminal-hide "['Escape']"
sleep 1
key 'imports.gi.Clutter.KEY_Escape'
expect 'the terminal after Escape' "$(shown)" false
ext_settings reset quick-terminal-hide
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
bind="(() => String(Main.wm.addKeybinding('quick-terminal-size-dec', Main.extensionManager.lookup('$uuid').stateObj._settings, imports.gi.Meta.KeyBindingFlags.NONE, imports.gi.Shell.ActionMode.NORMAL, () => {})))()"
[[ "$(ev "$bind")" != 0 ]] || fail 'the harness could not take the shortcut name'
ext_call Show
sleep 1
grep -q 'quick-terminal-size-dec was refused' "$sandbox/shell.log" || fail 'a refused name was not reported'
ext_call Hide
sleep 1
expect "the other extension's shortcut" "$(ev "$bind")" 0
ev "Main.wm.removeKeybinding('quick-terminal-size-dec'); 'removed'" >/dev/null
step 'a shortcut name taken by someone else is reported and left alone'

# Restarted so the interface file has to be read again, slowly this time.
relaunch() {
  gnome-extensions disable "$uuid"
  sleep 1
  gnome-extensions enable "$uuid"
  sleep 1
}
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
expect 'terminals after an impatient toggle' "$(ev "String(global.get_window_actors().filter(a=>a.meta_window.get_gtk_application_id()==='is.abn.GhosttyQuickTerminal').length)")" 1
echo 60 > "$sandbox/slow"
relaunch
ext_call Show
wait_shown || fail 'a tool that hangs kept the terminal from opening'
echo 3 > "$sandbox/slow"
relaunch
before=$(pgrep -c -P $shell_pid -f 'class=is.abn' || true)
ext_call Show
sleep 0.5
gnome-extensions disable "$uuid"
sleep 4
expect 'terminals launched by a disabled extension' "$(pgrep -c -P $shell_pid -f 'class=is.abn' || true)" "$before"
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

errors=$(grep -A3 -E 'JS ERROR|Gjs-CRITICAL|Shell-CRITICAL' "$sandbox/shell.log" || true)
if grep -qE "$uuid|GhosttyQuickTerminal" <<<"$errors"; then
  printf '%s\n' "$errors" >&2
  fail 'shell log has errors from the extension'
fi
if grep -q 'mapped_inhibit_count' "$sandbox/shell.log"; then fail 'unbalanced mapped inhibit'; fi
rm -rf "$XDG_RUNTIME_DIR/ghostty-quick-terminal/appearance-$WAYLAND_DISPLAY"*
step 'no extension errors in the shell log'
printf 'process: ok\n'
