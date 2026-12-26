---
type: Reference
title: Settings schema
description: Keys in the org.gnome.shell.extensions.droptty schema.
status: draft
---

# Settings schema

Schema id: `org.gnome.shell.extensions.droptty`.

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `droptty-toggle` | `as` | `['<Control>Escape']` | Keybinding that shows, focuses or hides the terminal |
| `droptty-size-inc` | `as` | `['<Control>Down']` | Keybinding that grows the focused terminal by 5 percent, the arrow following the edge a top drop grows towards; registered only while the terminal has the focus |
| `droptty-size-dec` | `as` | `['<Control>Up']` | Keybinding that shrinks the focused terminal by 5 percent, back the way it came; registered only while the terminal has the focus |
| `droptty-toggle-maximize` | `as` | `[]` | Keybinding that fills the work area with the focused terminal and puts it back |
| `droptty-opacity-inc` | `as` | `[]` | Keybinding that raises the background opacity by 5 percent and turns `override-opacity` on; registered only while the terminal has the focus |
| `droptty-opacity-dec` | `as` | `[]` | Keybinding that lowers it, the same way |
| `droptty-hide` | `as` | `[]` | Keybinding that hides the focused terminal; the preferences offer Escape for it. Registered only while the terminal has the focus |
| `maximize` | `b` | `false` | Fills the work area, leaving `size` and `span` untouched |
| `position` | `s` | `'config'` | Edge to drop from: `config`, `top`, `bottom`, `left`, `right` or `center` |
| `autohide` | `s` | `'config'` | Hide on focus loss: `config`, `on` or `off` |
| `animation` | `i` | `-1` | Animation duration in milliseconds, 0 to 2000; `-1` takes it from the Ghostty config |
| `hide-animation` | `i` | `-1` | Animation duration when hiding, 0 to 2000; `-1` takes as long as showing |
| `show-style` | `s` | `'slide'` | How the terminal comes into view: `slide` or `fade` |
| `hide-style` | `s` | `'slide'` | How it goes away: `slide` or `fade` |
| `monitor` | `s` | `'config'` | Monitor to drop on: `config`, `focused`, `primary`, `pointer`, or a connector name such as `DP-1` |
| `size` | `i` | `80` | Percentage of the work area along the drop axis, 10 to 100 |
| `span` | `i` | `100` | Percentage of the work area across the drop axis, 10 to 100; not used when centered |
| `alignment` | `s` | `'center'` | Where a partial span sits on its edge: `start`, `center` or `end` |
| `tab-bar` | `s` | `'bottom'` | Tab bar placement: `config`, `hidden`, `top` or `bottom` |
| `tab-bar-always` | `b` | `true` | Keeps the tab bar on screen with a single tab open |
| `override-opacity` | `b` | `false` | Use `opacity` instead of the Ghostty config |
| `opacity` | `d` | `0.95` | Background opacity, 0.1 to 1.0, when the override is on |
| `theme` | `s` | `''` | Ghostty theme for the drop-down terminal, a name from `ghostty +list-themes`; empty keeps the configured one |
| `theme-dark` | `s` | `''` | Ghostty theme while the system asks for dark; set with `theme` it becomes `light:a,dark:b` |
| `tab-bar-buttons` | `b` | `true` | Draws the tab bar as the title bar, the only arrangement in which GTK shows the new tab button, the open tabs button and the menu holding the splits |
| `tab-bar-window-controls` | `b` | `false` | Keeps the minimise and close buttons the tab bar brings along. Off hides them through a CSS file, since Ghostty has no setting for them |
| `tab-bar-menu` | `b` | `false` | Keeps Ghostty's main menu button in the tab bar. Off hides it the same way |
| `tab-menu` | `b` | `true` | Adds a new tab, closing the tab, copy, paste, the command palette and these preferences to the menu a secondary click on a tab opens, which Ghostty ships with one item in it. Reads the interface file out of the installed Ghostty, so it needs GLib's `gresource`; without it the menu stays as Ghostty ships it. Takes effect the next time the terminal starts |
| `keybinds` | `a{ss}` | `{}` | Combinations chosen for Ghostty's own actions, by action name, such as `new_tab` or `new_split:right`; empty leaves an action with none, and one that is not here keeps what the Ghostty config gives it |
| `tab-overview-shortcut` | `s` | `'ctrl+shift+g'` | Ghostty keybind that opens the native tab overview, written only to the file the drop-down terminal reads; empty writes nothing |
| `window-theme` | `s` | `'config'` | Window theme: `config`, `auto`, `system`, `light`, `dark` or `ghostty` |
| `font-size` | `i` | `0` | Font size in points, up to 72; `0` takes it from the Ghostty config |
| `padding` | `i` | `-1` | Window padding in pixels on both axes, up to 200; `-1` takes it from the Ghostty config |
| `cursor-style` | `s` | `'config'` | Cursor shape: `config`, `block`, `bar`, `underline` or `block_hollow` |
| `cursor-blink` | `s` | `'config'` | Cursor blink: `config`, `on` or `off` |
| `confirm-close` | `s` | `'config'` | Confirm closing a tab or split: `config`, `on` or `off` |
| `panel-icon` | `b` | `true` | Shows a top bar button that toggles the terminal |
| `update-check` | `b` | `false` | Asks GitHub once a day for the latest release |
| `update-check-asked` | `b` | `false` | Whether the question about that check was answered |
| `update-last-check` | `x` | `0` | Unix time of the last check that got an answer |
| `update-dismissed` | `s` | `''` | The release the daily check no longer announces |
| `carried-over` | `b` | `false` | Whether the settings saved by 0.2.5 were looked for |
| `ghostty-command` | `s` | `'ghostty'` | Program launched for the terminal; it must run Ghostty directly or `exec` it. No row in the preferences |
| `extra-args` | `as` | `[]` | Extra command line arguments for Ghostty |

Up to 0.2.5 the settings were in the
`org.gnome.shell.extensions.ghostty-quick-terminal` schema, which is shipped
next to this one so that they can be read. The first time the extension is
enabled, what was set there is copied here and left where it was. Four of the
shortcuts had no prefix then, `toggle`, `size-inc`, `size-dec` and
`toggle-maximize`, and are copied to the names they have now. Mutter keeps one
handler per name for all extensions together, which is why they carry a prefix.

Keys Ghostty defines are not duplicated here. See
[Configuration](../usage/configuration.md).
