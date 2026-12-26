---
type: Guide
title: Installation
description: Installing the extension from a release or from source.
status: draft
---

# Installation

## Requirements

- GNOME Shell 50 or 51 on Wayland.
- Ghostty 1.3 or later on the path.
- `make`, `glib-compile-schemas` and `gnome-extensions` to build it.

## Coming from upstream or 0.2.5

The original by abn, and this fork up to 0.2.5, have another extension id. They
cannot run next to this one, since both answer to the same D-Bus name. Remove
the old one before logging out, which ends its terminal:

```sh
gnome-extensions uninstall ghostty-quick-terminal@abn.is
```

The settings are kept, because both read them from the same place.

## From a release

Download the zip from the
[latest release](https://github.com/gnacho/gnome-extension-ghostty-quick-terminal/releases/latest)
and install it:

```sh
gnome-extensions install --force ghostty-quick-terminal@gnacho.github.io.shell-extension.zip
```

Then log out and back in, and enable it as below.

## Build and install

```sh
make build
make install
```

`make build` packs the extension into a zip under `dist/`. `make install`
installs that zip for the current user. GNOME Shell on Wayland only picks up
a new extension after you log out and back in. After that:

```sh
gnome-extensions enable ghostty-quick-terminal@gnacho.github.io
```

Press Control and Escape to drop the terminal down.
Press it again to put it away.

## New versions

The first time it runs, the extension asks whether it may check for new
versions. With a yes it asks GitHub once a day for the latest release. GitHub
sees the address of your connection and the name of the extension, and nothing
else is sent. The switch is on the Terminal page of the preferences, next to a
button that checks at once. Without a connection it tries again an hour later.

A notification says when there is a new version. Update downloads it, compares
it with the SHA-256 GitHub publishes for it, and leaves it for GNOME to install.
It loads the next time you log in, and until then the version in use stays as it
is. A version that does not support your GNOME is not installed. Closing the
notification leaves that version out of the daily check, and the button still
finds it.

GNOME only installs updates this way when its Extensions application or
Extension Manager is there, and only for an extension installed by the user. In
any other case the notification links to the release page.

## Uninstall

```sh
gnome-extensions uninstall ghostty-quick-terminal@gnacho.github.io
```
