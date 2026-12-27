---
type: Decision
title: The extension announces its own updates
description: With permission, the extension asks GitHub once a day for the latest release and leaves an accepted update where GNOME Shell installs its own, since the fork is not on extensions.gnome.org.
status: accepted
---

# The extension announces its own updates

## Context

GNOME updates extensions from extensions.gnome.org only. The fork is not
published there, so a release reaches nobody who does not go looking for it.

GNOME Shell keeps what it downloads in `extension-updates` under its data
directory. At the next login it moves each directory in there over the installed
extension, before loading any. It does so for whatever it finds, as long as an
application that manages extensions is installed. It empties the user's copy of
the extension first, so an update for a copy installed for the whole system
would be lost, and none is offered there.

## Decision

Once a day the extension reads the latest release from GitHub's API. A newer one
is announced in a notification, and accepting it downloads the zip, compares it
with the SHA-256 in the same answer, unpacks it with `gnome-extensions install`
in a directory of its own and moves the result to `extension-updates`. A version
that does not list the running GNOME is refused: GNOME would not load it, and
the part that could fetch the next one would be gone with it.

That directory is next to the extensions, and `gnome-extensions` is given it as
its cache as well as its data: it unpacks in the cache and cannot move the
result to another filesystem. It also runs with `GIO_USE_VFS=local`. With gvfs,
GIO tells a daemon of every file a program moves, and the daemon keeps a file
of its own in the data directory of that program. Here that is a directory
about to be removed, and a file that arrives during the removal, or after it,
leaves the directory behind.

Nothing is checked before the user agreed to it, and nothing is downloaded
without a click. The question comes back after a screen lock until it is
answered, since the lock takes the notification away.

An update cancelled while `gnome-extensions` unpacks, which is what disabling
the extension then does, kills the tool and waits for it to end before
removing the directory. Something the tool started can still write into it
after that, so any `droptty-<uuid>` directory left under the data directory
is removed the next time the extension loads.

The files in use are not touched. GNOME Shell keeps the code it loaded until the
session ends, and code from one version with the settings schema of another is a
mix nobody tested.

## Alternatives

**Install at once with `gnome-extensions install`.** It overwrites the files in
use, with the result above.

**A package per distribution.** It updates with the rest of the system and needs
no code here, but someone has to maintain each one. Nothing here prevents it.

**Publishing on extensions.gnome.org.** GNOME would do all of this by itself. It
is a step of its own, with a review that may ask for changes.

## Consequences

- The checksum finds a broken download. It comes from the same place as the
  file, so it is no protection against someone who can publish releases.
  Releases after 0.3.0 carry an attestation of the workflow and the commit the
  zip was built from, which a zip put there by hand does not have. It says
  where a zip was built and no more: whoever can push to the repository can
  still build a bad one there. Checking it takes `gh`, so the extension does
  not.
- If extensions.gnome.org ever carries the fork, this has to go: two sources of
  updates would compete, and its review is unlikely to accept it.
- With the check on, one timer a day runs while the terminal is idle, or one an
  hour while GitHub cannot be reached.

## Verification

`tests/run.js` covers comparing versions, reading a release and the time until
the next check. `test/headless/process.sh` runs the rest against a local server,
up to GNOME Shell installing the update from `extension-updates`. The update
it installs is made with the cache of the shell in `/dev/shm`, where that is
another filesystem, and the script then looks for a process that holds a file
of the work directory. The directory was seen to stay behind once, in the
container, and was not made to on purpose: what the script catches is the
daemon being told. A cancelled update is tried as well, with a slow stand-in
for the tool that starts a child to write into the work directory after the
tool is killed: the directory left goes when the extension loads again.
