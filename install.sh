#!/bin/sh
# Installs the latest release of Droptty for the user who runs it:
#
#   curl -fsSL https://raw.githubusercontent.com/gnacho/droptty/main/install.sh | sh
#   wget -qO- https://raw.githubusercontent.com/gnacho/droptty/main/install.sh | sh
#
# It asks GitHub for the latest release, downloads its zip, compares it with
# the checksum in the same answer and hands it to gnome-extensions. No other
# extension is removed and nothing is enabled.
set -eu

repo=gnacho/droptty
uuid=droptty@gnacho.github.io
zip=$uuid.shell-extension.zip
# The tests point these at a server of their own.
api=${DROPTTY_API:-https://api.github.com/repos/$repo}
downloads=${DROPTTY_DOWNLOADS:-https://github.com/$repo/releases/download}

die() {
    printf 'install: %s\n' "$*" >&2
    exit 1
}

# Both follow the redirect a release download answers with.
fetch() {
    if command -v curl > /dev/null 2>&1; then
        curl -fsSL --connect-timeout 20 --max-time 300 -o "$2" "$1"
    else
        wget -q -T 20 -O "$2" "$1"
    fi
}

# One field to a line, however the answer is laid out.
fields() {
    # shellcheck disable=SC2020 # three characters, each to a line break
    tr ',{}' '\n\n\n' < "$1"
}

# Nothing runs before the last line, so a script the network cut short does
# nothing at all.
main() {
    [ "$(id -u)" -ne 0 ] || die 'run it as the user the extension is for, not as root'
    command -v curl > /dev/null 2>&1 || command -v wget > /dev/null 2>&1 ||
        die 'curl or wget is needed and neither was found'
    for tool in gnome-extensions sha256sum awk find; do
        command -v "$tool" > /dev/null 2>&1 || die "$tool is needed and was not found"
    done

    data=${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell
    # gnome-extensions empties the copy that is there before it installs, and
    # through a link that is the directory the link points to.
    [ ! -L "$data/extensions/$uuid" ] ||
        die "$data/extensions/$uuid is a link: remove it and run this again"
    # A link inside the copy is just as bad: the tool would empty what it
    # points to.
    if [ -d "$data/extensions/$uuid" ] &&
        [ -n "$(find "$data/extensions/$uuid" -type l 2> /dev/null)" ]; then
        die "$data/extensions/$uuid has a link inside: remove it and run this again"
    fi
    mkdir -p "$data"
    # Next to where the extension ends up. gnome-extensions unpacks in the
    # cache directory and cannot move the result to another filesystem.
    work=$(mktemp -d "$data/droptty-install.XXXXXX")
    trap 'rm -rf "$work"' EXIT
    trap 'exit 1' HUP INT TERM

    fetch "$api/releases/latest" "$work/release.json" ||
        die "could not read the latest release from $api"
    tag=$(fields "$work/release.json" | awk -F'"' '$2 == "tag_name" { print $4; exit }')
    case $tag in
        '' | *[!A-Za-z0-9._-]*) die "$api did not say which release is the latest" ;;
    esac
    # GitHub gives the digest of a file after its name.
    sha=$(fields "$work/release.json" | awk -F'"' -v name="$zip" '
        $2 == "name" && $4 == name { found = 1 }
        found && $2 == "digest" { sub(/^sha256:/, "", $4); print $4; exit }')
    case $sha in
        *[!0-9a-f]*) sha= ;;
    esac
    [ ${#sha} -eq 64 ] ||
        die "release $tag has no package with a checksum. If it is new, try again in a while"

    fetch "$downloads/$tag/$zip" "$work/$zip" ||
        die "could not download $downloads/$tag/$zip"
    [ "$(sha256sum "$work/$zip" | cut -d' ' -f1)" = "$sha" ] ||
        die 'the download does not match its checksum'

    had=
    [ ! -d "$data/extensions/$uuid" ] || had=yes
    XDG_CACHE_HOME=$work gnome-extensions install --force "$work/$zip" ||
        die 'gnome-extensions could not install the package'
    # An update the extension had left for the next login would be put over
    # what was just installed.
    rm -rf "$data/extension-updates/$uuid"

    if [ -n "$had" ]; then
        printf 'Droptty %s is installed over the copy that was there.\n' "${tag#v}"
        printf 'Log out and back in to load it. Until then the session runs\n'
        printf 'the old code on the new files. If it was not enabled, do it then:\n'
        printf '  gnome-extensions enable %s\n' "$uuid"
    else
        printf 'Droptty %s is installed. Log out and back in, then enable it:\n' "${tag#v}"
        printf '  gnome-extensions enable %s\n' "$uuid"
    fi
    for old in ghostty-quick-terminal@abn.is ghostty-quick-terminal@gnacho.github.io; do
        [ -d "$data/extensions/$old" ] || continue
        printf '\n%s is installed too, and both take the same shortcut.\n' "$old"
        printf 'Unless you mean to keep it, remove it before logging out:\n'
        printf '  gnome-extensions uninstall %s\n' "$old"
    done
}

main "$@"
