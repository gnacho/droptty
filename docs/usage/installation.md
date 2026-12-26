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

This fork has the same extension id as the original by abn. Installing one
replaces the other.

## From a release

Download the zip from the
[latest release](https://github.com/gnacho/gnome-extension-ghostty-quick-terminal/releases/latest)
and install it:

```sh
gnome-extensions install --force ghostty-quick-terminal@abn.is.shell-extension.zip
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
gnome-extensions enable ghostty-quick-terminal@abn.is
```

Press Control and Escape to drop the terminal down.
Press it again to put it away.

## Uninstall

```sh
gnome-extensions uninstall ghostty-quick-terminal@abn.is
```
