---
type: Decision
title: The extension has an id of its own
description: The extension id becomes ghostty-quick-terminal@gnacho.github.io so that GNOME never takes another extension for an update of this one, while the settings schema and the D-Bus name stay.
status: accepted
---

# The extension has an id of its own

## Context

Up to 0.2.5 the extension used the id `ghostty-quick-terminal@abn.is`. GNOME
Shell sends the ids of the installed extensions to extensions.gnome.org, and
downloads whatever the site has under them. If the site ever had an extension
under that id, GNOME could put it in place of this one.

## Decision

The id is `ghostty-quick-terminal@gnacho.github.io`.

The settings schema, its path, the D-Bus name and Ghostty's application id stay
as they were. Settings survive the change that way, and scripts that call
`Toggle` keep working.

## Consequences

- To GNOME this is another extension. Coming from 0.2.5 it has to be installed
  and enabled once, and the old one removed.
- An extension with the old id and this one cannot run at the same time, since
  they share the D-Bus object and the settings.
- The zip in the releases changes its name with the id.
