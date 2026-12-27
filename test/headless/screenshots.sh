#!/usr/bin/env bash
# Takes the pictures the readme shows: the terminal dropped down, the first
# page of the preferences and the shortcuts page, each in English and Spanish
# and in light and dark. Every language and kind gets a headless shell of its
# own, isolated the way run.sh is, so nothing of the desktop is in them.
#
# Usage: test/headless/screenshots.sh <zip> <uuid> [hero|prefs|shortcuts]...
#
# HERO_REV is the revision whose history the terminal shows, by default the
# latest tag, so that the picture does not show work in progress.
set -Eeuo pipefail
trap 'printf "screenshots: stopped at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

zip=$(realpath "$1")
uuid=$2
shift 2
root=$(git rev-parse --show-toplevel)
out=$root/assets
app=io.github.gnacho.Droptty

# One run of this script for each language and kind, which ONE_SHOT names.
if [[ -z "${ONE_SHOT:-}" ]]; then
  (($#)) || set -- hero prefs shortcuts
  for shot in "$@"; do
    case $shot in
      hero | prefs | shortcuts) ;;
      *)
        printf 'screenshots: %s is not hero, prefs or shortcuts\n' "$shot" >&2
        exit 1
        ;;
    esac
  done
  for lang in en es; do
    for shot in "$@"; do
      ONE_SHOT=$shot-$lang "$0" "$zip" "$uuid"
    done
  done
  printf 'screenshots: ok\n'
  exit 0
fi

[[ $ONE_SHOT =~ ^(hero|prefs|shortcuts)-(en|es)$ ]] || {
  printf 'screenshots: ONE_SHOT is for the script itself, leave it unset\n' >&2
  exit 1
}
shot=${ONE_SHOT%-*}
lang=${ONE_SHOT#*-}
sandbox=$root/build/screenshots/$shot-$lang
extensions=$sandbox/data/gnome-shell/extensions

export XDG_CONFIG_HOME=$sandbox/config XDG_DATA_HOME=$sandbox/data XDG_CACHE_HOME=$sandbox/cache
export WAYLAND_DISPLAY=wayland-droptty-$shot-$lang GNOME_SHELL_SESSION_MODE=user
# Without it the shell comes up with mutter's defaults rather than GNOME's,
# and the panel shows four fixed workspaces.
export XDG_CURRENT_DESKTOP=GNOME
if [[ $lang == es ]]; then
  export LC_ALL=es_ES.UTF-8 LANGUAGE=es
else
  export LC_ALL=en_US.UTF-8 LANGUAGE=en
fi
unset DISPLAY XDG_SESSION_ID XDG_SESSION_TYPE

fail() {
  printf 'screenshots: FAIL %s\n' "$1" >&2
  if [[ -f "$sandbox/shell.log" ]]; then grep -iE "droptty|JS ERROR" "$sandbox/shell.log" | tail -15 >&2 || true; fi
  exit 1
}

if [[ "${HEADLESS_INNER:-}" != 1 ]]; then
  rm -rf "$sandbox"
  # Without the locale gettext answers in English and says nothing.
  grep -qiE "^${LC_ALL%.*}\.utf-?8$" < <(locale -a 2>/dev/null) || fail "the locale $LC_ALL is not on this machine"
  mkdir -p "$sandbox"/{config/ghostty,cache,home} "$extensions/$uuid" "$out"
  unzip -q -o "$zip" -d "$extensions/$uuid"
  glib-compile-schemas "$extensions/$uuid/schemas"
  if [[ $shot == hero ]]; then
    # The directory the prompt and the tab name, with the history of a release.
    git clone -q "$root" "$sandbox/droptty"
    git -C "$sandbox/droptty" checkout -q --detach "${HERO_REV:-$(git -C "$root" describe --tags --abbrev=0)}"
    # In a home of its own: bash without its startup files cuts the history
    # file it finds down to 500 lines, and git, ls and readline would put
    # what they read in yours into the picture.
    cat > "$sandbox/hero.sh" <<SH
#!/bin/sh
export HOME="$sandbox/home"
unset HISTFILE INPUTRC LS_COLORS
cd "$sandbox/droptty" || exit 1
printf '\\033]2;droptty\\007'
git --no-pager log --oneline --no-decorate --color=always -6
ls --color=always
PS1='\\[\\033[1;34m\\]\\W\\[\\033[0m\\] \\$ ' exec bash --norc --noprofile
SH
    chmod +x "$sandbox/hero.sh"
    printf 'theme = light:Adwaita,dark:Adwaita Dark\ncommand = %s\ncursor-style-blink = false\napp-notifications = no-config-reload\nwindow-padding-x = 10\nwindow-padding-y = 8\n' \
      "$sandbox/hero.sh" > "$sandbox/config/ghostty/config"
  fi
  exec env HEADLESS_INNER=1 dbus-run-session -- "$0" "$zip" "$uuid"
fi

if [[ $shot == hero ]]; then monitor=1600x800; else monitor=1280x960; fi

gsettings set org.gnome.shell welcome-dialog-last-shown-version \
  "$(gnome-shell --version | awk '{print $3}')"
gsettings set org.gnome.desktop.interface enable-hot-corners false
gsettings set org.gnome.desktop.interface color-scheme default

gjs -m "$root/test/headless/fake-systemd.js" "$sandbox/scopes" > "$sandbox/systemd.log" 2>&1 &
systemd_pid=$!
sleep 1
gnome-shell --unsafe-mode --headless --wayland --no-x11 --virtual-monitor "$monitor" \
  --wayland-display "$WAYLAND_DISPLAY" > "$sandbox/shell.log" 2>&1 &
shell_pid=$!
trap 'kill $systemd_pid $shell_pid 2>/dev/null; wait $systemd_pid $shell_pid 2>/dev/null' EXIT

shell_call() {
  gdbus call --session --dest org.gnome.Shell --object-path /org/gnome/Shell --method "$@"
}
ext_call() {
  gdbus call --session --dest org.gnome.Shell \
    --object-path /org/gnome/Shell/Extensions/Droptty \
    --method "$app.$1" >/dev/null
}
ev() {
  local res
  res=$(shell_call org.gnome.Shell.Eval "$1")
  [[ "$res" == "(true, "* ]] || { printf 'eval failed: %s\n' "$res" >&2; return 1; }
  python3 -c 'import ast,json,sys; print(json.loads(ast.literal_eval(sys.argv[1][7:-1])))' "$res"
}
ext_settings() {
  local op=$1
  shift
  GSETTINGS_SCHEMA_DIR=$extensions/$uuid/schemas \
    gsettings "$op" org.gnome.shell.extensions.droptty "$@"
}
# Each picture is taken in light and in dark. The wait is for the shell, the
# terminal and the preferences to have drawn themselves again.
both_schemes() {
  local scheme
  for scheme in light dark; do
    if [[ $scheme == dark ]]; then
      gsettings set org.gnome.desktop.interface color-scheme prefer-dark
    else
      gsettings set org.gnome.desktop.interface color-scheme default
    fi
    sleep 4
    "$@" "$sandbox/taken.png"
    if [[ -f "$out/$name-$lang-$scheme.png" ]] && same_picture "$sandbox/taken.png" "$out/$name-$lang-$scheme.png"; then
      rm "$sandbox/taken.png"
      printf 'screenshots: assets/%s-%s-%s.png is as it was\n' "$name" "$lang" "$scheme"
    else
      mv "$sandbox/taken.png" "$out/$name-$lang-$scheme.png"
      printf 'screenshots: assets/%s-%s-%s.png\n' "$name" "$lang" "$scheme"
    fi
  done
}
# The shell writes the time into the file. A picture that came out the same
# keeps the file it had, so that git lists only the ones that changed.
same_picture() {
  python3 - "$1" "$2" <<'PY'
import struct
import sys


def chunks(path):
    data = open(path, 'rb').read()
    at, found = 8, []
    while at < len(data):
        size, kind = struct.unpack('>I4s', data[at:at + 8])
        if kind != b'tEXt':
            found.append(data[at:at + 12 + size])
        at += 12 + size
    return found


sys.exit(chunks(sys.argv[1]) != chunks(sys.argv[2]))
PY
}
whole_screen() {
  gdbus call --session --dest org.gnome.Shell.Screenshot --object-path /org/gnome/Shell/Screenshot \
    --method org.gnome.Shell.Screenshot.Screenshot false false "$1" >/dev/null
}
area() {
  gdbus call --session --dest org.gnome.Shell.Screenshot --object-path /org/gnome/Shell/Screenshot \
    --method org.gnome.Shell.Screenshot.ScreenshotArea "$1" "$2" "$3" "$4" false "$5" >/dev/null
}

for _ in $(seq 30); do
  sleep 1
  kill -0 $shell_pid 2>/dev/null || fail "shell exited during startup (see build/screenshots/$shot-$lang/shell.log)"
  shell_call org.gnome.Shell.Extensions.ListExtensions >/dev/null 2>&1 && break
done
sleep 2
ev 'Main.overview.hide(); "desktop"' >/dev/null
[[ "$(gsettings get org.gnome.mutter dynamic-workspaces)" == true ]] || fail "the shell came up without GNOME's defaults"
ev '(() => { const seat = global.stage.get_context().get_backend().get_default_seat(); const T = imports.gi.Clutter.InputDeviceType; globalThis.ptr = seat.create_virtual_device(T.POINTER_DEVICE); return "devices"; })()' >/dev/null
# Nothing goes over the picture. The shell hears the sound of the desktop it
# runs on and shows its bar when headphones come or go, and the extension
# asks about new versions.
ev '(() => { const osd = Main.osdWindowManager; if (typeof osd.show !== "function" && typeof osd.showAll !== "function") throw new Error("the shell shows its bar some other way"); osd.show = osd.showAll = () => {}; Main.messageTray.bannerBlocked = true; return "quiet"; })()' >/dev/null
ext_settings set update-check-asked true
gnome-extensions enable "$uuid"
sleep 2

if [[ $shot == hero ]]; then
  name=hero
  terminal="global.get_window_actors().map(a=>a.meta_window).find(w=>w.get_gtk_application_id()===\"$app\")"
  ext_settings set size 75
  ext_call Show
  for _ in $(seq 40); do
    [[ "$(ev "String($terminal?.get_compositor_private().visible ?? 'none')")" == true ]] && break
    sleep 0.25
  done
  [[ "$(ev "String($terminal?.get_compositor_private().visible ?? 'none')")" == true ]] || fail 'the terminal did not open'
  sleep 3
  # The pointer out of the picture.
  ev 'globalThis.ptr.notify_absolute_motion(imports.gi.GLib.get_monotonic_time(), 1599, 799); "moved"' >/dev/null
  both_schemes whole_screen
else
  name=screenshot-$shot
  # As in run.sh: the preferences host started by hand, and the window found
  # by its title, which is the name of the extension.
  gjs -m /usr/share/gnome-shell/org.gnome.Shell.Extensions > "$sandbox/prefs.log" 2>&1 &
  prefs_pid=$!
  trap 'kill $prefs_pid $systemd_pid $shell_pid 2>/dev/null; wait $prefs_pid $systemd_pid $shell_pid 2>/dev/null' EXIT
  for _ in $(seq 15); do
    sleep 1
    owner=$(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
      --method org.freedesktop.DBus.NameHasOwner org.gnome.Shell.Extensions 2>/dev/null || true)
    [[ "$owner" == *true* ]] && break
  done
  gdbus call --session --dest org.gnome.Shell.Extensions --object-path /org/gnome/Shell/Extensions \
    --method org.gnome.Shell.Extensions.OpenExtensionPrefs "$uuid" '' '{}' >/dev/null
  title=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["name"])' "$extensions/$uuid/metadata.json")
  prefs="global.get_window_actors().map(a=>a.meta_window).find(w=>w.get_title()===\"$title\")"
  for _ in $(seq 40); do
    [[ "$(ev "String(Boolean($prefs))")" == true ]] && break
    sleep 0.5
  done
  [[ "$(ev "String(Boolean($prefs))")" == true ]] || { sed -n '1,20p' "$sandbox/prefs.log" >&2; fail 'the preferences did not open'; }
  sleep 2
  # The size of the pictures in assets/.
  ev "$prefs.move_resize_frame(true, 240, 70, 800, 820); 'resized'" >/dev/null
  sleep 3
  read -r x y w h <<<"$(ev "(() => { const r = $prefs.get_frame_rect(); return [r.x, r.y, r.width, r.height].join(' '); })()")"
  [[ "$w $h" == '800 820' ]] || fail "the preferences are $w by $h, not 800 by 820"
  # The pointer off the window.
  away="globalThis.ptr.notify_absolute_motion(imports.gi.GLib.get_monotonic_time(), $((x + w - 4)), $((y + h + 30))); 'moved'"
  ev "$away" >/dev/null
  if [[ $shot == shortcuts ]]; then
    # The page is another process's widget, so it is opened with a click on
    # its tab, the fourth in the header. Nothing here can ask it which page
    # is up, so what is caught is a click that changed nothing.
    sleep 1
    area "$x" "$y" "$w" "$h" "$sandbox/first-page.png"
    ev "(() => { const {GLib, Clutter} = imports.gi; const t = () => GLib.get_monotonic_time(); globalThis.ptr.notify_absolute_motion(t(), $((x + 600)), $((y + 22))); globalThis.ptr.notify_button(t(), Clutter.BUTTON_PRIMARY, Clutter.ButtonState.PRESSED); globalThis.ptr.notify_button(t(), Clutter.BUTTON_PRIMARY, Clutter.ButtonState.RELEASED); return 'clicked'; })()" >/dev/null
    ev "$away" >/dev/null
    sleep 2
    area "$x" "$y" "$w" "$h" "$sandbox/clicked.png"
    [[ -s "$sandbox/first-page.png" && -s "$sandbox/clicked.png" ]] || fail 'no picture of the window around the click'
    ! same_picture "$sandbox/first-page.png" "$sandbox/clicked.png" || fail 'the click on the fourth tab changed nothing'
  fi
  both_schemes area "$x" "$y" "$w" "$h"
fi
# The appearance files a terminal leaves behind.
rm -rf "$XDG_RUNTIME_DIR/droptty/appearance-$WAYLAND_DISPLAY"*
