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

Ghostty is started with `--linux-cgroup=always`, which has it ask systemd for
a scope for the program in each tab and split. Ghostty does that by default
only when it runs as a single instance, and the extension starts it with
single instance off. The flag is on the command line and not in the pinned
config so that it can be undone: `--linux-cgroup=never` in the extra
arguments comes later and wins.

## Alternatives

**Always keep the process and end it a little later.** A timer that outlives
`disable()` is what the extension review forbids, and the terminal would linger
after being turned off.

**Launch through `systemd-run --scope`.** It puts a second program between the
shell and Ghostty, and makes systemd a requirement.

**Give the scope `OOMPolicy=continue` and keep the tabs in it.** Measured, the
other tabs survive a program the kernel kills.
`GnomeDesktop.start_systemd_scope` takes no properties, so the extension would
have to call `StartTransientUnit` itself, and the tabs would still be one
cgroup to `systemd-oomd`, which kills every process in the cgroup it picks.

**Set `linux-cgroup` in the pinned config.** Nothing the user wrote could undo
it then. The pinned file is for what the drop-down cannot lose, and this is a
default that somebody may have a reason to turn off.

**Leave the flag out when the user's config sets `linux-cgroup`.** It is the
only way to honour the user's main config, which the flag overrides. The
extension reads that config in the background and would have to have it
before the first launch. A user who wants the scopes off has the extra
arguments.

## Consequences

- The kept process relies on the state the shell sets, which is not a
  documented interface. If it changed, the worst case is the old behaviour or
  a process that ends with the session.
- Between spawning and the move, Ghostty is in the shell's unit. The programs
  in the terminal start later and are born in the scope if the move is done by
  then.
- The scope of the process keeps systemd's default `OOMPolicy`, `stop`. The
  programs in the tabs are no longer in it, so one killed for memory ends its
  own tab and leaves the others and Ghostty alone.
- Where `systemd-oomd` runs, a tab is a cgroup it can pick by itself. Before,
  the tabs were in the scope of the process, which carries no mark of its own
  and is picked only where something above it is marked. That is read from
  its code and not measured, as said under Verification.
- Where systemd does not grant a scope, Ghostty logs an error and a warning,
  the tab stays in the scope of the process, and its program starts about
  0.2 s later, after waiting for the scope.
- `linux-cgroup-memory-limit` and `linux-cgroup-processes-limit` in the user's
  Ghostty config, which do nothing without the scopes, take effect for each
  tab.
- `linux-cgroup-hard-fail` takes effect too. Somebody who has it on and no
  systemd to ask gets a tab whose program never starts, where before the
  setting did nothing.
- A launch passed through before Ghostty has started has no process to keep. It
  is started over by the `enable()` that follows.

## Verification

`test/headless/process.sh` disables another extension with the terminal open
and hidden and checks the process and its shell are the same, and that
disabling this extension still ends them. A stand-in for systemd records the
scope and the pid it was asked to hold, for the terminal and for the program
in it.

What systemd does with those scopes was measured by hand, on systemd 263 with
Ghostty 1.3.1 and 1.4.0 and a headless compositor: two tabs, a `MemoryMax`
set on a scope with `systemctl`, and a program in the second tab that
allocates past it. With both tabs in the scope of the process and the limit on
that scope, the kernel killed the program and systemd stopped the scope, which
ended the first tab and Ghostty. With a scope per tab and the limit on the
second tab's, the program was killed and the first tab and Ghostty kept
running.

Ghostty's reference says the scopes make starting up slower by a hundred
milliseconds or so, and gives that as the reason for its default. Seven runs
each way under systemd did not show it: the time from starting Ghostty to a
command running in the first tab had a median of 537 ms with the scopes and
548 ms without.

Who wins was measured the same way, on both versions. The flag wins over
`linux-cgroup = never` in the user's config, a file that config imports wins
over the flag, and a `--linux-cgroup=never` later on the command line wins
over the flag too.

With no systemd on the session bus, both versions logged
`creating transient cgroup scope failed` and
`unable to create transient systemd scope` and started the tab all the same.
Its first command took a median of 193 ms longer to run on 1.4.0 and 209 ms
longer on 1.3.1, over five runs each way. Ghostty's `pre_exec.zig` has the
program wait up to 250 ms to find itself in the scope. With
`linux-cgroup-hard-fail = true` in the config as well, the command never ran,
three times out of three on each version, and it ran every time with
`--linux-cgroup=never` after the flag.

systemd reported the scope of a tab with `MemoryHigh` and `TasksMax` taken
from `linux-cgroup-memory-limit` and `linux-cgroup-processes-limit`, and with
`ManagedOOMMemoryPressure=kill`, on both versions. `systemd-oomd` was not
running, so what it does with a scope per tab was not measured.

It was read instead, in the sources of systemd 255, 257 and 259 and in its
manual, in the sources of Ghostty 1.3.1 and 1.4.0, and in the packages of two
distributions. None of what follows was seen to happen.

Ghostty sets no pressure limit of its own on the scope of a tab, so the one
in `oomd.conf` applies, memory pressure over 60% for 30 s. The manual of
`systemd-oomd` says a unit marked `kill` is not a candidate itself unless
one above it is marked too. The code takes it whenever nothing is below it:
`recursively_get_cgroup_context` in `src/oom/oomd-manager.c` starts at the
watched cgroup and keeps it when it has no children. The scope of a tab is
taken to have none, and no live one was looked at for it. The same file
takes what a user's own systemd reports for the cgroups that user owns,
which is where these scopes are. So when the pressure inside the scope of
one tab stays over the limit, that tab is all there is to kill.
`linux-cgroup-memory-limit` can make such pressure by itself: it becomes
`MemoryHigh`, and the kernel's documentation of `memory.high` says a cgroup
over it is throttled and put under heavy reclaim pressure.

Fedora and Ubuntu also watch from higher up, and both shorten the 30 s to
20 s. The `systemd-oomd-defaults` package of Fedora 44, which Workstation
installs by default, marks every slice of the user's systemd with `kill` at
80%. The `systemd-oomd` package of Ubuntu 24.04 and 26.04, which is in the
desktop image of both, marks `user@.service` with `kill` at 50%. With the
session under pressure, every cgroup with nothing below it is a candidate
and the one with the most reclaim activity goes first. That can be one tab,
or the scope of the process, which takes every tab with it. With
`--linux-cgroup=never` in the extra arguments the terminal is a single
candidate, Ghostty with all its tabs.

Only a machine that runs `systemd-oomd` can tell whether the tab using the
memory is the one picked when the pressure is in the session, and how long
that takes.
