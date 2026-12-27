# Droptty

[English](README.md) | [Español](README.es.md)

[![Release](https://img.shields.io/github/v/release/gnacho/droptty)](https://github.com/gnacho/droptty/releases/latest)
[![License: AGPL-3.0-or-later](https://img.shields.io/badge/license-AGPL--3.0--or--later-blue)](LICENSE)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/hero-en-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/hero-en-light.png">
  <img alt="Ghostty dropped down from the top of a GNOME desktop, with its tab bar along the bottom edge" src="assets/hero-en-light.png" width="800">
</picture>

A drop-down terminal for [Ghostty](https://ghostty.org) on GNOME with Wayland.
Ghostty does the terminal: all credit for it goes to the
[Ghostty project](https://ghostty.org) and its authors. Droptty places its
window, slides it in and out, and adds the tabs, shortcuts and settings I
wanted.

Ghostty has a quick terminal of its own, but on Linux it needs the
`wlr-layer-shell` protocol, and Mutter does not implement it. So the shell
places the window, keeps it on top and slides it in and out, and Ghostty does
everything a terminal does, with your own config.

## Why Droptty

I was using ddterm. It draws the terminal with VTE, copying and pasting had
rough edges (in opencode over an SSH connection, for one), some keyboard
shortcuts did not fit (Shift+Enter and Ctrl+Enter reached my programs as a
plain Enter), and it sits on a dated stack. Ghostty is the right terminal for
GNOME today and the safe bet for the future, so I built Droptty to have it drop
down from the top of the screen.

## What it adds

Compared with the 0.2.1 build, whose settings are the shortcut, the size, the
Ghostty command and its arguments:

| | 0.2.1 | Droptty |
|---|---|---|
| Tabs | Bar at the top, from the second tab on | Bar at the bottom, the top or hidden, with buttons for new tab, splits and open tabs |
| Tab menu | Change the title | Also new tab, close, copy, paste, command palette and preferences |
| Monitor | Primary or under the pointer | Also the focused one, or a fixed one by name |
| Size | Along the drop axis | Also the width and alignment, and maximize |
| Keyboard | Toggle | Also resize, maximize, opacity, and hide with Escape |
| Ghostty's keybinds | From your Ghostty config | Can be changed for the drop-down terminal alone |
| Taken shortcuts | Not checked | Warns and names the GNOME action that has them |
| Look | From your Ghostty config | Own theme, opacity, font size, padding and cursor |
| Animation | One duration | Separate for showing and hiding, sliding or fading |
| Top bar icon | None | Toggles the terminal, with a small menu |
| New versions | None | Says when there is one and installs it, if you turn it on |
| Languages | English | English, Spanish, French, German, Portuguese (Brazil), Italian, Russian, Chinese (Simplified), Japanese and Korean |
| Turning off another extension | Can end the terminal | Leaves it running |

Two defaults differ as well: the shortcut is Ctrl+Escape, because grave is a
dead key on a Spanish keyboard, and the terminal opens at 80 percent of the
screen.

## Screenshots

**Position, size and behaviour**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-prefs-en-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/screenshot-prefs-en-light.png">
  <img alt="Preferences with rows for position, monitor, size, span, maximize and animation" src="assets/screenshot-prefs-en-light.png" width="500">
</picture>

**Shortcuts, the shell's and Ghostty's**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-shortcuts-en-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="assets/screenshot-shortcuts-en-light.png">
  <img alt="Shortcuts page with rows to toggle, maximize, grow, shrink and change the opacity, and a switch to hide with Escape" src="assets/screenshot-shortcuts-en-light.png" width="500">
</picture>

## Install

You need GNOME Shell 50 or 51 on Wayland, and Ghostty 1.3 or later on the path.
I use it on GNOME 51 with Ghostty 1.4.

```sh
curl -fsSL https://raw.githubusercontent.com/gnacho/droptty/main/install.sh | sh
```

[The script](install.sh) downloads the latest release, compares it with the
SHA-256 GitHub publishes for it and installs it for your user. It removes no
other extension and enables nothing. `wget -qO-` works in place of
`curl -fsSL`, and the same steps by hand are on the
[installation page](docs/usage/installation.md#from-a-release-by-hand).

If you have a build with the old extension id, up to 0.2.5 or another one that
shares it, remove it before logging out. Droptty copies your settings from it
the first time it is enabled:

```sh
gnome-extensions uninstall ghostty-quick-terminal@abn.is
```

A build of `main` from between 0.2.5 and the rename to Droptty is
`ghostty-quick-terminal@gnacho.github.io`, and is removed the same way. The
shortcuts set there and the settings added after 0.2.5 are not copied.

Log out and back in, then enable it:

```sh
gnome-extensions enable droptty@gnacho.github.io
```

To update, run the installer command again, or turn on the daily check on the
About page of the preferences. An update loads the next time you log in.
To remove it:

```sh
gnome-extensions uninstall droptty@gnacho.github.io
```

`main` can be ahead of the last release. To build it yourself:

```sh
git clone https://github.com/gnacho/droptty.git
cd droptty
make build
make install
```

## Use

| Shortcut | Does |
|---|---|
| Ctrl+Escape | Shows the terminal, focuses it or puts it away |
| Ctrl+Down, Ctrl+Up | Grow and shrink it while it has the keyboard |
| Ctrl+Shift+G | Opens the tab overview |

All of them can be changed in the preferences. The rest of Ghostty's keybinds
work as in any other window. A right click on a tab opens the tab menu, and one
inside the terminal opens Ghostty's.

Scripts can toggle the terminal over D-Bus:

```sh
gdbus call --session --dest org.gnome.Shell \
  --object-path /org/gnome/Shell/Extensions/Droptty \
  --method io.github.gnacho.Droptty.Toggle
```

## Configure

Position, autohide, animation and screen start from your Ghostty config:

```
quick-terminal-position = bottom
quick-terminal-autohide = true
quick-terminal-animation-duration = 0.15
```

The preferences can override them, and hold nearly everything else. What you
change there reaches the drop-down terminal alone, and your other Ghostty
windows stay as they are.

```sh
gnome-extensions prefs droptty@gnacho.github.io
```

Every setting is explained in the
[configuration guide](docs/usage/configuration.md).

## Limits

- Tabs are not restored after logging out. Ghostty can only save its windows on
  macOS.
- The tab menu needs the `gresource` tool from GLib's development package.
  Without it the terminal works and the menu stays as Ghostty ships it.
- It is not on extensions.gnome.org.

## How it works

The extension starts a Ghostty process of its own and finds its window by
process id. Hiding asks Mutter to stop showing the window, so the shell and
other extensions see it as hidden, and nothing runs while it is away except the
daily check for a new version, if you turned it on. Locking the screen keeps the
process, and disabling the extension ends it.

The decisions behind this are in [docs/adr](docs/adr/index.md).

## Develop

```sh
make check          # lint, schema, metadata, unit tests and the installer
make test/headless  # drive the built extension in a private headless shell
make help           # everything else
```

Bugs and ideas go in
[the issues](https://github.com/gnacho/droptty/issues). The
[docs](docs/index.md) cover the design, and [AGENTS.md](AGENTS.md) the working
conventions.

## Credits and license

Ghostty does the terminal, and all credit for it goes to the
[Ghostty project](https://ghostty.org) and its authors: the terminal, its
rendering, its configuration and everything it does are theirs. Droptty only
places its window on the screen and adds the tabs, shortcuts and settings
around it.

ddterm was a reference for behaviour, and none of its code is here.

Droptty is not affiliated with the Ghostty project.

Droptty is licensed under [AGPL-3.0-or-later](LICENSE). The portions that remain
under the [MIT license](LICENSE.MIT) keep their notice there.
