---
type: Decision
title: The Ghostty process outlives other extensions and leaves the shell's unit
description: The process is kept when the shell disables this extension only to disable another one, and runs in a systemd scope of its own rather than in GNOME Shell's unit.
status: accepted
---

# The Ghostty process outlives other extensions and leaves the shell's unit

## Context

Two things tied the programs in the terminal to events that have nothing to
do with it.

GNOME Shell keeps extensions in the order they were enabled. To disable one it
disables every extension enabled after it, last first, and enables them again.
An extension is not told which of the two is happening to it. Ending Ghostty in
`disable()` therefore ended the terminal, and whatever ran in it, when some
other extension was turned off or updated.

What the shell spawns also stays in the shell's cgroup. Its unit,
`org.gnome.Shell@user.service`, has `OOMPolicy=stop`, under which systemd stops
the whole unit when one of its processes is killed for memory. A build in the
terminal counts as one of them.

## Decision

In `disable()` the extension reads its own state from the extension manager.
The shell sets it to deactivating before disabling an extension for itself, and
leaves it active when only passing through. While it is active, the process,
its window id, whether it was shown and the config read from Ghostty are kept
the way they are across a lock, and picked up by the `enable()` that follows.
Unlike on a lock, an open terminal stays open with autohide on, since nobody
left it.

After spawning Ghostty the extension asks systemd for a scope with
`GnomeDesktop.start_systemd_scope`, the call the shell makes for the
applications it launches. Where that fails, on a system without systemd for
instance, the terminal stays where it was and a warning is logged.

## Alternatives

**Always keep the process and end it a little later.** A timer that outlives
`disable()` is what the extension review forbids, and the terminal would linger
after being turned off.

**Launch through `systemd-run --scope`.** It puts a second program between the
shell and Ghostty, and makes systemd a requirement.

## Consequences

- The kept process relies on the state the shell sets, which is not a
  documented interface. If it changed, the worst case is the old behaviour or
  a process that ends with the session.
- Between spawning and the move, Ghostty is in the shell's unit. The programs
  in the terminal start later and are born in the scope if the move is done by
  then.

- The scope has systemd's default `OOMPolicy`, `stop`, so a program killed for
  memory in one tab can still end the other tabs. The session is out of its
  reach, which is what this decision is about.
- A launch passed through before Ghostty has started has no process to keep. It
  is started over by the `enable()` that follows.

## Verification

`test/headless/process.sh` disables another extension with the terminal open
and hidden and checks the process and its shell are the same, and that
disabling this extension still ends them. A stand-in for systemd records the
scope and the pid it was asked to hold. The effect of the scope under memory
pressure has not been measured.
