---
type: Decision
title: A script installs the latest release
description: install.sh, run with one line from the readme, downloads the latest release, compares it with its checksum and installs it with gnome-extensions. It removes no other extension, enables nothing, and installs over a copy that is already there.
status: accepted
---

# A script installs the latest release

## Context

Installing from a release was two commands in the readme: download the zip and
run `gnome-extensions install` on it. Coming back from a release whose updater
did not work would have been the same two, by hand.

The two commands hide a trap. `gnome-extensions install` unpacks the zip in the
cache directory and moves the result to the data directory. A directory cannot
be moved to another filesystem that way, so where `~/.cache` and
`~/.local/share` are on different ones the command stops with "Can't
recursively copy directory". With `--force` it has removed the installed copy
by then. This is in
[`command-install.c`](https://github.com/GNOME/gnome-shell/blob/51.2/subprojects/extensions-tool/src/command-install.c)
of GNOME Shell, the same file in 50.5 and 51.2, and was tried with 51.2.

## Decision

`install.sh`, at the root of the repository and served from `main`, installs
the latest release for the user who runs it:

```sh
curl -fsSL https://raw.githubusercontent.com/gnacho/droptty/main/install.sh | sh
```

It reads the latest release from GitHub's API, downloads the zip, compares it
with the SHA-256 in the same answer and runs `gnome-extensions install --force`
on it, with the cache pointed at a work directory next to the extensions. It
downloads with `curl`, or with `wget` where there is no `curl`.

It is POSIX `sh`, and all of it is in a function called on the last line, so a
script the network cut short runs nothing.

It refuses to run as root. It does not remove another extension with the old
id, 0.2.5, or a build of `main` from before the new name, and prints the
command for each instead: `ghostty-quick-terminal@abn.is` is the old id, and
somebody may want that other extension next to this one with another shortcut.
It does not enable the extension, which GNOME Shell does not know of before
the next login.

It stops where the installed copy is a link, as somebody working on the
extension may have made to a checkout. `gnome-extensions install --force`
empties the copy that is there first, and through a link that is the directory
the link points to. That was tried: the directory was left empty. The copy
being a directory of its own does not help where it has a link to a directory
inside: the tool emptied the directory behind that link in the same trial. For
that the script looks for links inside the copy too, which makes `find` one
more tool it needs.

Over a copy of Droptty that is there it installs at once, and removes an update
waiting in `extension-updates`, which GNOME would otherwise put over it at the
next login. [0015](0015-the-extension-announces-its-own-updates.md) turned
installing at once down for the updater. Here somebody asked for it at a
terminal and is told to log out, and the other way is not always there: GNOME
installs what is in `extension-updates` only with an application that manages
extensions, and a script cannot ask the shell whether it would.

## Alternatives

**Leave it at the two commands.** Nothing to keep and nothing to test. They
fail where the cache is on another filesystem, compare the download with
nothing, and say nothing of an older extension that takes the same shortcut.

**A file with the checksum next to the zip.** The usual way. GitHub already
computes one and gives it in the answer that names the release, the extension
reads it there, and 0.3.0 has it. A file would be worth the same and would be
one more thing for the release workflow to publish.

**Check the attestation.** It takes `gh`, logged in. The installation page says
how to do it by hand.

**Check the versions of GNOME and Ghostty.** The script would have to open the
zip to learn what a release supports. The readme says what is needed above the
line that runs the script.

**Stage the update as the extension does.** See the decision.

## Consequences

- The line runs what is on `main` at that moment, unread. Whoever can push to
  the repository decides what it does, as they decide what is in a release.
  Some people do not run scripts from the network, and the steps by hand stay
  on the installation page.
- The checksum is worth what 0015 says: it finds a broken download, and comes
  from the same place as the file.
- After installing over a copy in use, the session goes on with the code it
  loaded, and what it reads from the directory from then on is of the new
  version: the preferences, which open in a process of their own, and
  `droptty.conf`. That is the mix 0015 avoided, and nobody has run it. The
  script says to log out.
- The script comes from `main` and the zip from the latest release, so the
  script has to go on installing a release made before it changed.
- GitHub answers sixty requests an hour from an address that sends no token.
  A run makes one, and from a busy shared address it can be refused.
- One more script to keep, with its test.
- `make install` runs the same tool and had both traps. It gives the tool a
  cache next to the extensions and stops at a link, or at one inside the copy,
  and the installation page says both of installing by hand. `make uninstall`
  stops at a link as well: GNOME Shell empties the directory of the extension
  it uninstalls, and through a link that is the directory the link points to.
  A link inside the copy it only removes.

## Verification

`test/install.sh`, which `make check` runs, serves the zip of the tree as a
made-up release from a local server and runs the script against it with the
real `gnome-extensions`, under `sh` and, where they are installed, `dash` and
`busybox sh`. It covers a first install, a second one over it with an update
waiting and both older extensions present, a zip that does not match its
checksum, a release without its package, no release, an answer on a single
line, the cache on another filesystem, a home with a space in its name and no
`XDG_DATA_HOME`, a copy that is a link, one that has a link inside, `wget`
without `curl`, root, a machine
without the tools, and the script cut short at every thirteenth byte. CI has
`dash` and no `busybox`. It passed under all three in a container with GNOME
Shell 50.5.

The test was seen to fail with each of these taken out of the script: the
comparison of the checksum, the cache next to the extensions, removing the
waiting update, refusing root, the download with `wget`, taking the checksum
of the file by its name, keeping everything inside the function, the data
directory under the home, and stopping at a link, outside or inside the copy.

Against release 0.3.0 the script was run with data directories of its own
under `sh` and `busybox sh` with `curl` and the real `gnome-extensions`, and
in a Debian 13 container under `dash` with `mawk` and `wget`, where a stand-in
for `gnome-extensions` was handed a zip with the published checksum.

Not tried: logging in after it on a real session, and running it over a copy
that is enabled and in use. Nor `make uninstall` in a session: what GNOME
Shell does to a link was seen by running its `recursivelyDeleteDir` alone.
