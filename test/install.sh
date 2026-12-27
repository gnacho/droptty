#!/usr/bin/env bash
# Runs install.sh against a server of its own, with the real gnome-extensions
# and everything it writes under build/install. Nothing of GNOME has to be
# running, and nothing outside the machine is asked.
#
# Usage: test/install.sh <zip> <uuid>
set -Eeuo pipefail
trap 'printf "install: stopped at line %s: %s\n" "$LINENO" "$BASH_COMMAND" >&2' ERR

zip=$(realpath "$1")
uuid=$2
root=$(cd "$(dirname "$0")/.." && pwd)
script=$root/install.sh
sandbox=$root/build/install
github=$sandbox/github
asset=$uuid.shell-extension.zip
tag=v99.0.0
data=$sandbox/data
cache=$sandbox/cache
home=$sandbox/homes/plain
installed=$data/gnome-shell/extensions/$uuid
staged=$data/gnome-shell/extension-updates/$uuid
olds=(ghostty-quick-terminal@abn.is ghostty-quick-terminal@gnacho.github.io)
out=

fail() {
  printf 'install: FAIL %s\n' "$1" >&2
  [[ -z "$out" ]] || printf '%s\n' "$out" >&2
  exit 1
}
step() { printf 'install: %s\n' "$1"; }
expect() { [[ "$2" == "$3" ]] || fail "$1: expected $3, got $2"; }
said() { [[ "$out" == *"$2"* ]] || fail "$1: nothing about '$2'"; }

rm -rf "$sandbox"
mkdir -p "$sandbox"/{bin,root,tmp} "$github/api/releases" "$github/download/$tag"
cp "$zip" "$github/download/$tag/$asset"
sum=$(sha256sum "$zip" | cut -d' ' -f1)
other=$(printf 'other' | sha256sum | cut -d' ' -f1)

# Stands before the real tool and keeps what it was asked.
cat > "$sandbox/bin/gnome-extensions" <<SH
#!/bin/sh
printf '%s\n' "\$*" >> "$sandbox/calls"
exec "$(command -v gnome-extensions)" "\$@"
SH
# The script refuses root, which is who runs this in a container.
printf '#!/bin/sh\necho 1000\n' > "$sandbox/bin/id"
printf '#!/bin/sh\necho 0\n' > "$sandbox/root/id"
chmod +x "$sandbox/bin/gnome-extensions" "$sandbox/bin/id" "$sandbox/root/id"
# A path with what the script always needs, the tools named and no others.
only() {
  local dir=$sandbox/$1 tool
  shift
  mkdir -p "$dir"
  cp "$sandbox/bin/id" "$dir/id"
  for tool in mktemp mkdir tr awk cut rm sha256sum find "$@"; do
    ln -s "$(command -v "$tool")" "$dir/$tool"
  done
}
only bare
only nognome curl
if command -v wget > /dev/null; then
  only nocurl wget glib-compile-schemas
  ln -s "$sandbox/bin/gnome-extensions" "$sandbox/nocurl/gnome-extensions"
fi

# Laid out the way GitHub answers, with another file before the package and
# notes that name it. The argument is what follows that file.
publish() {
  cat > "$github/api/releases/latest" <<JSON
{
  "url": "https://api.github.com/repos/gnacho/droptty/releases/1",
  "tag_name": "$tag",
  "name": "$tag",
  "assets": [
    {
      "url": "https://api.github.com/repos/gnacho/droptty/releases/assets/1",
      "name": "notes.txt",
      "uploader": {
        "login": "github-actions[bot]",
        "id": 1
      },
      "size": 5,
      "digest": "sha256:$other",
      "browser_download_url": "https://github.com/gnacho/droptty/releases/download/$tag/notes.txt"
    }$1
  ],
  "body": "The package is \"name\": \"$asset\", {with} \"digest\": \"sha256:$other\""
}
JSON
}
package() {
  cat <<JSON
,
    {
      "url": "https://api.github.com/repos/gnacho/droptty/releases/assets/2",
      "name": "$asset",
      "uploader": {
        "login": "github-actions[bot]",
        "id": 1
      },
      "size": 1,
      "digest": "sha256:$1",
      "browser_download_url": "https://github.com/gnacho/droptty/releases/download/$tag/$asset"
    }
JSON
}

far=
python3 -u -m http.server --bind 127.0.0.1 --directory "$github" 0 > "$sandbox/server.log" 2>&1 &
server_pid=$!
trap '[[ -z "$far" ]] || rm -rf "$far"; kill $server_pid 2>/dev/null || true; wait $server_pid 2>/dev/null || true' EXIT
port=
for _ in $(seq 50); do
  port=$(sed -n 's/.* port \([0-9]*\).*/\1/p' "$sandbox/server.log" | head -1)
  [[ -z "$port" ]] || break
  sleep 0.1
done
[[ -n "$port" ]] || fail 'the server did not start'
url=http://127.0.0.1:$port

path=$sandbox/bin:$PATH
# Sets out and status. Without an argument the shell reads the script from
# its input, as it does at the end of a pipe.
#
# The home is one of the test's as well, so a script that lost track of the
# data directory would not find the real one. With gvfs, GIO tells a daemon of
# every file gnome-extensions moves and the daemon writes a file of its own in
# the data directory, at a moment of its choosing, so GIO is kept from it.
where=(XDG_DATA_HOME="$data")
run() {
  status=0
  out=$(env "${where[@]}" PATH="$path" HOME="$home" XDG_CACHE_HOME="$cache" TMPDIR="$sandbox/tmp" \
    GIO_USE_VFS=local DROPTTY_API="$url/api" DROPTTY_DOWNLOADS="$url/download" "${shell[@]}" "$@" 2>&1) || status=$?
}
# GNU Wget2, which is wget in Fedora, keeps lock files of its HSTS and HPKP
# stores in the temporary directory, so that directory is cleared as well:
# the check after the first install would see the ones of the shell before.
empty() {
  rm -rf "$data" "$cache" "$sandbox/calls" "$sandbox/homes" "$sandbox/tree" \
    "$sandbox/tmp" "$sandbox/inner"
  mkdir -p "$data" "$cache" "$sandbox/tmp"
  : > "$sandbox/calls"
}
calls() { wc -l < "$sandbox/calls"; }
# Nothing asked of GNOME's tool, and nothing left behind.
untouched() {
  expect "$1, what gnome-extensions was asked" "$(calls)" 0
  expect "$1, what is left in the data directory" "$(find "$data" -mindepth 2 | wc -l)" 0
}

tried=0
shells=("$(command -v sh)")
for extra in dash busybox; do
  if command -v "$extra" > /dev/null; then
    shells+=("$(command -v "$extra")$([[ $extra != busybox ]] || printf ' sh')")
  fi
done

for name in "${shells[@]}"; do
  read -r -a shell <<< "$name"
  # busybox answers id by itself and never looks for the one above.
  if [[ "$(env PATH="$path" "${shell[@]}" -c 'id -u')" == 0 ]]; then
    step "skipped $name, which has an id of its own and runs as root here"
    continue
  fi
  step "with $name"
  tried=$((tried + 1))

  empty
  publish "$(package "$sum")"
  run "$script"
  expect 'a first install' "$status" 0
  [[ "$(cat "$sandbox/calls")" == "install --force $data/gnome-shell/droptty-install."*"/$asset" ]] \
    || fail "what gnome-extensions was asked: $(cat "$sandbox/calls")"
  expect 'the extension in place' "$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["uuid"])' \
    "$installed/metadata.json")" "$uuid"
  [[ -f "$installed/schemas/gschemas.compiled" ]] || fail 'the settings schema was not compiled'
  said 'a first install' "Droptty ${tag#v} is installed."
  said 'a first install' "gnome-extensions enable $uuid"
  expect 'what is left next to the extensions' "$(ls -A "$data/gnome-shell")" extensions
  expect 'what is left in the temporary directory' "$(ls -A "$sandbox/tmp")" ''
  step 'a first install puts the release in place and says how to enable it'

  touch "$installed/stale"
  mkdir -p "$staged" "${olds[@]/#/$data/gnome-shell/extensions/}"
  run "$script"
  expect 'a second install' "$status" 0
  [[ -f "$installed/metadata.json" && ! -e "$installed/stale" ]] || fail 'the copy that was there was not replaced'
  [[ ! -e "$staged" ]] || fail 'the update left for the next login is still there'
  said 'a second install' 'is installed over the copy that was there'
  said 'a second install' "gnome-extensions enable $uuid"
  for old in "${olds[@]}"; do
    [[ -d "$data/gnome-shell/extensions/$old" ]] || fail "$old was removed"
    said 'a second install' "gnome-extensions uninstall $old"
  done
  step 'a second one replaces the copy, drops a pending update and leaves older extensions alone'

  touch "$installed/kept"
  : > "$sandbox/calls"
  publish "$(package "$other")"
  run "$script"
  expect 'a download that does not match' "$status" 1
  said 'a download that does not match' 'the download does not match its checksum'
  expect 'what gnome-extensions was asked about it' "$(calls)" 0
  [[ -f "$installed/kept" ]] || fail 'the copy that was there was touched'
  expect 'work directories left' "$(find "$data/gnome-shell" -maxdepth 1 -name 'droptty-install.*' | wc -l)" 0
  step 'a download that does not match its checksum is not installed'

  empty
  publish ''
  run "$script"
  expect 'a release without its package' "$status" 1
  said 'a release without its package' "release $tag has no package with a checksum."
  untouched 'a release without its package'
  rm "$github/api/releases/latest"
  run "$script"
  expect 'no release to read' "$status" 1
  said 'no release to read' 'could not read the latest release'
  untouched 'no release to read'
  step 'a release without its package, or none at all, stops it'

  printf '{"tag_name":"%s","assets":[{"name":"%s","digest":"sha256:%s"}]}' \
    "$tag" "$asset" "$sum" > "$github/api/releases/latest"
  run "$script"
  expect 'an answer on a single line' "$status" 0
  [[ -f "$installed/metadata.json" ]] || fail 'an answer on a single line installed nothing'
  step 'an answer on a single line is read the same'

  publish "$(package "$sum")"
  if [[ -w /dev/shm && "$(stat -c %d /dev/shm)" != "$(stat -c %d "$sandbox")" ]]; then
    empty
    far=$(mktemp -d /dev/shm/droptty-install.XXXXXX)
    near=$cache
    cache=$far
    run "$script"
    cache=$near
    rm -rf "$far"
    far=
    expect 'the cache on another filesystem' "$status" 0
    [[ -f "$installed/metadata.json" ]] || fail 'the cache on another filesystem installed nothing'
    step 'a cache on another filesystem is no obstacle'
  else
    step 'skipped the cache on another filesystem, /dev/shm is not one'
  fi

  # What everybody has: no XDG_DATA_HOME, and a home that may have a space.
  empty
  home="$sandbox/homes/with space"
  where=(-u XDG_DATA_HOME)
  run "$script"
  where=(XDG_DATA_HOME="$data")
  expect 'under the home' "$status" 0
  [[ -f "$home/.local/share/gnome-shell/extensions/$uuid/metadata.json" ]] \
    || fail 'without XDG_DATA_HOME nothing was installed under the home'
  expect 'what there is under the home besides the extension' \
    "$(cd "$home" && find . -mindepth 1 -not -path "./.local/share/gnome-shell/extensions/$uuid*" | sort | tr '\n' ' ')" \
    './.local ./.local/share ./.local/share/gnome-shell ./.local/share/gnome-shell/extensions '
  home=$sandbox/homes/plain
  step 'without XDG_DATA_HOME it installs under the home, space and all'

  # A copy that is a link, as somebody working on the extension may have.
  empty
  mkdir -p "$sandbox/tree" "$(dirname "$installed")"
  touch "$sandbox/tree/work"
  ln -s "$sandbox/tree" "$installed"
  run "$script"
  [[ -f "$sandbox/tree/work" ]] || fail 'the directory the link points to was emptied'
  expect 'over a link' "$status" 1
  said 'over a link' 'is a link'
  expect 'what gnome-extensions was asked over a link' "$(calls)" 0
  step 'a copy that is a link is left alone, and so is what it points to'

  # A link inside a copy that is a directory of its own. GNOME's tool would
  # empty what that link points to.
  empty
  mkdir -p "$installed" "$sandbox/inner"
  touch "$sandbox/inner/work"
  ln -s "$sandbox/inner" "$installed/link"
  run "$script"
  [[ -f "$sandbox/inner/work" ]] || fail 'the directory the inner link points to was emptied'
  expect 'over a link inside' "$status" 1
  said 'over a link inside' 'has a link inside'
  expect 'what gnome-extensions was asked over a link inside' "$(calls)" 0
  [[ -L "$installed/link" ]] || fail 'the copy with the link inside was touched'
  step 'a link inside the copy is left alone, and so is what it points to'

  if [[ -d "$sandbox/nocurl" ]]; then
    empty
    path=$sandbox/nocurl
    run "$script"
    path=$sandbox/bin:$PATH
    expect 'with wget and no curl' "$status" 0
    [[ -f "$installed/metadata.json" ]] || fail 'with wget and no curl it installed nothing'
    step 'without curl it downloads with wget'
  else
    step 'skipped wget, there is none here'
  fi

  empty
  path=$sandbox/root:$sandbox/bin:$PATH
  if [[ "$(env PATH="$path" "${shell[@]}" -c 'id -u')" == 0 ]]; then
    run "$script"
    expect 'as root' "$status" 1
    said 'as root' 'not as root'
    expect 'what gnome-extensions was asked as root' "$(calls)" 0
    expect 'what root left in the data directory' "$(find "$data" -mindepth 1 | wc -l)" 0
  else
    step "skipped root, $name has an id of its own"
  fi
  path=$sandbox/nognome
  run "$script"
  expect 'without the tool of GNOME' "$status" 1
  said 'without the tool of GNOME' 'gnome-extensions is needed and was not found'
  path=$sandbox/bare
  # busybox has a wget of its own as well.
  if ! env PATH="$path" "${shell[@]}" -c 'command -v wget' > /dev/null 2>&1; then
    run "$script"
    expect 'without curl or wget' "$status" 1
    said 'without curl or wget' 'curl or wget is needed and neither was found'
  fi
  path=$sandbox/bin:$PATH
  step 'root, and a machine without the tools, are told why not'

  empty
  size=$(wc -c < "$script")
  last=$(tail -n 1 "$script" | wc -c)
  for ((n = 1; n <= size - last; n += 13)); do
    run < <(head -c "$n" "$script")
    expect "cut after $n bytes, what gnome-extensions was asked" "$(calls)" 0
    expect "cut after $n bytes, what is left in the data directory" "$(find "$data" -mindepth 1 | wc -l)" 0
  done
  run < "$script"
  expect 'read whole from a pipe' "$status" 0
  [[ -f "$installed/metadata.json" ]] || fail 'read whole from a pipe it installed nothing'
  step 'cut short by the network it does nothing, and whole from a pipe it installs'
done

# make install hands the same tool the package of the tree, and has the same
# two things to go around. It runs twice: the second time there is a copy for
# the tool to remove first.
# The bus is one that is not there: whatever goes wrong, nothing here gets
# to ask the session the test runs in.
run_make() {
  status=0
  out=$(env -u MAKEFLAGS -u MFLAGS -u MAKELEVEL PATH="$path" HOME="$home" XDG_DATA_HOME="$data" \
    XDG_CACHE_HOME="$cache" GIO_USE_VFS=local DBUS_SESSION_BUS_ADDRESS="unix:path=$sandbox/no-bus" \
    make -C "$root" --no-print-directory "$1" 2>&1) || status=$?
}
empty
if [[ -w /dev/shm && "$(stat -c %d /dev/shm)" != "$(stat -c %d "$sandbox")" ]]; then
  far=$(mktemp -d /dev/shm/droptty-install.XXXXXX)
  near=$cache
  cache=$far
else
  step 'skipped make install with the cache on another filesystem, /dev/shm is not one'
fi
run_make install
expect 'make install' "$status" 0
run_make install
if [[ -n "$far" ]]; then
  cache=$near
  rm -rf "$far"
  far=
fi
expect 'make install over a copy' "$status" 0
[[ -f "$installed/metadata.json" ]] || fail 'make install over a copy left no extension'
expect 'what make install left next to the extensions' "$(ls -A "$data/gnome-shell")" extensions
step 'make install puts the package in place, over a copy too'

empty
mkdir -p "$sandbox/tree" "$(dirname "$installed")"
touch "$sandbox/tree/work"
ln -s "$sandbox/tree" "$installed"
run_make install
[[ -f "$sandbox/tree/work" ]] || fail 'make install emptied the directory the link points to'
[[ "$status" -ne 0 ]] || fail 'make install went on over a link'
said 'make install over a link' 'is a link'
expect 'what make install asked gnome-extensions to install over a link' \
  "$(grep -c '^install' "$sandbox/calls" || true)" 0
step 'make install stops at a copy that is a link'

# make uninstall asks GNOME Shell, which empties the directory behind a link
# the same way. Here the tool only keeps what it was asked: the real one
# would ask the session this runs in.
mkdir -p "$sandbox/asks"
cat > "$sandbox/asks/gnome-extensions" <<SH
#!/bin/sh
printf '%s\n' "\$*" >> "$sandbox/calls"
SH
chmod +x "$sandbox/asks/gnome-extensions"
path=$sandbox/asks:$PATH
run_make uninstall
path=$sandbox/bin:$PATH
[[ "$status" -ne 0 ]] || fail 'make uninstall went on over a link'
said 'make uninstall over a link' 'is a link'
expect 'what make uninstall asked gnome-extensions over a link' \
  "$(grep -c '^uninstall' "$sandbox/calls" || true)" 0
[[ -L "$installed" && -f "$sandbox/tree/work" ]] || fail 'make uninstall touched the link or what it points to'
step 'make uninstall stops at a copy that is a link'

empty
mkdir -p "$installed" "$sandbox/inner"
touch "$sandbox/inner/work"
ln -s "$sandbox/inner" "$installed/link"
run_make install
[[ -f "$sandbox/inner/work" ]] || fail 'make install emptied the directory an inner link points to'
[[ "$status" -ne 0 ]] || fail 'make install went on over a link inside the copy'
said 'make install over a link inside' 'has a link inside'
expect 'what make install asked gnome-extensions to install over a link inside' \
  "$(grep -c '^install' "$sandbox/calls" || true)" 0
[[ -L "$installed/link" ]] || fail 'make install touched the copy with the link inside'
step 'make install stops at a copy with a link inside'

[[ "$tried" -gt 0 ]] || fail 'no shell here could be tried'
printf 'install: ok\n'
