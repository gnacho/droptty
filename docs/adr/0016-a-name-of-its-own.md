---
type: Decision
title: The project has a name of its own
description: The project is renamed Droptty from an earlier name, with its own extension id, settings schema, D-Bus name and application id, because Ghostty's name is not ours to use. What 0.2.5 saved is copied over once.
status: accepted
---

# The project has a name of its own

## Context

Up to 0.2.5 the extension had an earlier name that carried Ghostty's. The
Ghostty project asks projects it is not affiliated with to keep "Ghostty" out
of their name
([discussion 12371](https://github.com/ghostty-org/ghostty/discussions/12371)),
and has had another project renamed for that
([noctty issue 119](https://github.com/amanthanvi/noctty/issues/119)). The
[review guidelines](https://gjs.guide/extensions/review-guidelines/review-guidelines.html)
of extensions.gnome.org do not take brand names without permission either.
Both cases were about projects built on Ghostty's code. Nobody has said whether
an extension that starts an unmodified Ghostty is meant too.

"Quick terminal" is also the name of a feature of Ghostty, the one that does
not work on GNOME. A bug here is easy to take for a bug there.

[0014](0014-an-extension-id-of-its-own.md) gave the extension an id of its
own and kept the settings schema, the D-Bus name and the application id, which
carried the old name and the `is.abn` prefix. No release was made in between.

## Decision

The project is called Droptty, and what it puts on the screen is a drop-down
terminal. Ghostty is named where the text says what the extension works with.

| | Up to 0.2.5 | Now |
|---|---|---|
| Extension id | `ghostty-quick-terminal@abn.is` | `droptty@gnacho.github.io` |
| Settings schema | `org.gnome.shell.extensions.ghostty-quick-terminal` | `org.gnome.shell.extensions.droptty` |
| D-Bus object | `/org/gnome/Shell/Extensions/GhosttyQuickTerminal` | `/org/gnome/Shell/Extensions/Droptty` |
| D-Bus interface | `is.abn.GhosttyQuickTerminal` | `io.github.gnacho.Droptty` |
| Application id of the terminal | `is.abn.GhosttyQuickTerminal` | `io.github.gnacho.Droptty` |
| Translation domain | `ghostty-quick-terminal` | `droptty` |

The shortcut keys take a `droptty-` prefix. The `quick-terminal-` keys of the
Ghostty config keep their names, which are Ghostty's.

The schema of 0.2.5 is shipped next to the new one. The first time the
extension is enabled it copies what was set under the old schema, the
shortcuts to the names they have now, and records that in `carried-over`. The
old values are left where they are, because an extension with the old schema
keeps its settings in the same place.

This amends 0014: the id changes once more, and the schema, the D-Bus name and
the application id no longer stay.

## Alternatives

**Ask for permission to keep the name.** Nobody was asked. An answer could come
after 0.3.0 was out under the old name, and renaming then would cost whoever
had installed it a second change of id.

**Rename what is seen and nothing else.** The name and the repository would
change, and the schema, the D-Bus name and the application id would go on
carrying the old name. Settings would need no copying. This one and an
extension with the old schema would still share their settings and could not
run side by side, and cleaning up later would mean copying settings after all,
with a release out.

**Move the settings instead of copying them.** An extension with the old schema
reads the same place and would lose them.

## Consequences

- To GNOME this is another extension, as in 0014. Coming from 0.2.5 it is
  installed and enabled once, and the old one removed.
- A script that calls `Toggle` over D-Bus needs the new object path and
  interface.
- What 0.2.5 saved is copied once. A later change to the old settings is not
  followed.
- Droptty and an extension with the old schema share nothing but the default
  shortcut.
- The schema of 0.2.5 stays in the package for as long as somebody may come
  from it. A package that leaves it out loses the copy and nothing else: the
  extension logs a warning and goes on.
- A build of `main` from after 0.2.5 kept its shortcuts and the settings it
  added under names the schema of 0.2.5 does not have. Those are not copied.
  No release had them.

## Verification

The unit tests copy made-up settings and check that it happens once, that a
newer value is not overwritten, that the old ones are left alone, and that
every key of the 0.2.5 schema is in the new one under its name or its new
name, with the same type. `test/headless/process.sh` sets a shortcut and the
size under the old schema before the extension is first enabled, and checks
that both arrive, that the old ones stay, and that a second start does not
copy them again.
