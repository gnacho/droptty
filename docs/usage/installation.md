---
type: Guide
title: Installation
description: Installing the extension from a release, with the script or by hand, or from source.
status: draft
---

# Installation

## Requirements

- GNOME Shell 50 or 51 on Wayland.
- Ghostty 1.3 or later on the path.
- `make`, `glib-compile-schemas` and `gnome-extensions` to build it.

## Coming from 0.2.5

A build with the old extension id, `ghostty-quick-terminal@abn.is`, is another
extension to GNOME, and takes Ctrl+Escape unless it is given another shortcut.
That includes Droptty up to 0.2.5 and another extension that shares the id.
Remove it before logging out, which ends its terminal:

```sh
gnome-extensions uninstall ghostty-quick-terminal@abn.is
```

The first time Droptty is enabled it copies the settings saved under that id,
and leaves them where they were. A script that toggled the terminal over D-Bus
needs the [new names](configuration.md#from-the-command-line).

A build of `main` from after 0.2.5 and before the new name is
`ghostty-quick-terminal@gnacho.github.io`, and is removed the same way. The
shortcuts set there and the settings added after 0.2.5 are not copied, and
have to be set again.

## From a release

```sh
curl -fsSL https://raw.githubusercontent.com/gnacho/droptty/main/install.sh | sh
```

[The script](https://github.com/gnacho/droptty/blob/main/install.sh) asks
GitHub for the latest release, downloads its zip, compares it with the SHA-256
GitHub publishes for it and installs it with `gnome-extensions`. It downloads
with `wget` where there is no `curl`, and `wget -qO-` in place of `curl -fsSL`
fetches the script itself. It does not run as root, removes no other extension
and enables nothing.

Then log out and back in, and enable it as below.

Where Droptty is already installed, the script puts the latest release over
that copy. That is the way out if [Update](#new-versions) ever fails. Until
you log out the session goes on with the code it had loaded, and with the
preferences and the `droptty.conf` of the new version, so log out soon after.
It stops if that copy is a link to another directory, or has a link to one
inside, which `gnome-extensions` would empty.
[Decision record 0017](../adr/0017-a-script-installs-the-latest-release.md)
has the reasons.

## From a release, by hand

Download the zip from the
[latest release](https://github.com/gnacho/droptty/releases/latest)
and install it:

```sh
gnome-extensions install --force droptty@gnacho.github.io.shell-extension.zip
```

Then log out and back in, and enable it as below.

`gnome-extensions` unpacks the zip in `~/.cache` and moves the result to
`~/.local/share`, which it cannot do when the two are on different
filesystems. It stops with "Can't recursively copy directory", and with
`--force` it has removed the installed copy by then. Pointing the cache at the
data directory for that one command avoids it, which is what the script does
with a directory of its own:

```sh
XDG_CACHE_HOME=~/.local/share gnome-extensions install --force droptty@gnacho.github.io.shell-extension.zip
```

If the copy that is installed is a link to another directory, or has a link
to one inside it, remove the link first: `gnome-extensions` would empty that
directory.

## Build and install

```sh
make build
make install
```

`make build` packs the extension into a zip under `dist/`. `make install`
installs that zip for the current user, with a cache next to the extensions,
and stops at a link, or at one inside the copy, for the reasons above. GNOME
Shell on Wayland only picks up a new extension after you log out and back in.
After that:

```sh
gnome-extensions enable droptty@gnacho.github.io
```

Press Control and Escape to drop the terminal down.
Press it again to put it away.

## New versions

The first time it runs, the extension asks whether it may check for new
versions. With a yes it asks GitHub once a day for the latest release. GitHub
sees the address of your connection and the name of the extension, and nothing
else is sent. The switch is on the About page of the preferences, next to a
button that checks at once. Without a connection it tries again an hour later.

A notification says when there is a new version. Update downloads it, compares
it with the SHA-256 GitHub publishes for it, and leaves it for GNOME to install.
It loads the next time you log in, and until then the version in use stays as it
is. A version that does not support your GNOME is not installed. Closing the
notification leaves that version out of the daily check, and the button still
finds it.

Releases after 0.3.0 also carry an attestation that says which workflow built
the zip and from which commit. The extension does not look at it. Whoever
downloads a release by hand can, with GitHub's `gh` logged in:

```sh
gh attestation verify droptty@gnacho.github.io.shell-extension.zip \
  --repo gnacho/droptty \
  --signer-workflow gnacho/droptty/.github/workflows/release.yml
```

GNOME only installs updates this way when its Extensions application or
Extension Manager is there, and only for an extension installed by the user. In
any other case the notification links to the release page.

Ubuntu 26.04 and 26.10 install neither, and there the notification asks for
the Extensions application. It is the package `gnome-shell-extension-prefs`
on 26.04 and `gnome-extensions-app` on 26.10, where the old name still
installs it. With it installed, the button that checks at once finds the new
version again and offers to update.

## Uninstall

```sh
gnome-extensions uninstall droptty@gnacho.github.io
```

If the installed copy is a link to another directory, remove the link
instead: GNOME Shell would empty that directory. `make uninstall` runs the
command above and stops at a link. A link inside the copy is removed with it,
without touching what it points to.
