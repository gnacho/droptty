---
type: Guide
title: Testing
description: Unit tests for pure modules, the test of the installer and the headless integration harness.
status: draft
---

# Testing

## Unit tests

```sh
make test
```

Runs `tests/run.js` under `gjs`. It covers the pure modules: geometry
(including drag-handle rectangles and pointer/frame size percentages),
Ghostty config parsing, monitor resolution, the appearance file, the
overrides applied on top of the Ghostty config, how an output is named,
the window action list and shortcut conflict matching. Add a case there whenever those modules change.

`lib/desktopShortcuts.js` reads real GSettings, so it is not in that suite.
It needs nothing from the shell, though, so it can be exercised straight
from `gjs` against the schemas on the machine.

## The installer

```sh
make test/install
```

`make test/install` packs the tree, and `test/install.sh` serves the zip as a
made-up release from a server on the loopback address and runs `install.sh`
against it, with the real `gnome-extensions` and its home, data, cache and
temporary directories under `build/install/`. Nothing of GNOME has to be
running and nothing outside the machine is asked. It runs once under `sh` and,
where they are installed, under `dash` and `busybox sh`. `make check` runs it
after the unit tests.

Each run covers a first install, a second one over it, a zip that does not
match its checksum, a release without its package or none at all, the cache on
another filesystem, a home with a space in its name, a copy that is a link,
one that has a link inside, `wget` without `curl`, root, and the script cut
short the way a lost connection would leave it. At the end it runs `make
install` twice with the cache on another filesystem, `make install` and `make
uninstall` over a copy that is a link, and `make install` over one with a link
inside.

It needs `python3` for the server, and `curl`. Without `wget` it skips that
step and says so. Where `wget` is GNU Wget2, as in Fedora, the locks of its
HSTS and HPKP stores stay in the temporary directory, so the test clears it
before each shell. The steps with the cache borrow `/dev/shm` for it. Where
that is not another filesystem the one of the script is skipped, and
`make install` runs with the cache where it was and says so. `make uninstall`
is given a `gnome-extensions` that only keeps what it was asked, since the
real one would ask the session the test runs in. `install.sh` refuses
root, which is who runs the test in CI, so the test puts an `id` of its own
before the real one.

## Headless integration

```sh
make test/headless
```

Boots an isolated GNOME Shell in headless mode on a private session bus,
with its own config, data and cache directories so nothing touches your
session. It installs the built extension there, enables it, calls the D-Bus
`Toggle` method, checks that a Ghostty window owned by the extension sits at
the expected rectangle, hides and shows it again, checking each time that
Mutter itself reports the window hidden, then showing and focused, switches
workspaces and locks the screen to check visibility is preserved, also with a
second window in the terminal's process, both visible and hidden with the
other window minimised, verifies focus restoration never switches workspaces,
drags the open edge and triggers a window-manager resize to check `size`
persists across hide and show, changes the Ghostty config
and checks the terminal moved, turns autohide on and checks that `wl-copy`
completes without hiding the terminal while another window does hide it,
turns the panel icon on and clicks it with a virtual pointer, presses the
resize shortcuts with a virtual keyboard and checks a hidden terminal is
left alone, changes the theme of the terminal that is already open and reads
the luminance of its strip to see the reload reached it, reads the config
files off the running Ghostty process to see the appearance comes before the
pinned file, presses the tab overview shortcut at Ghostty itself and measures
the screen to see the grid of tabs open and Escape close it, points the
monitor setting at an
output that is not connected, narrows the terminal to half its edge and
checks each alignment puts it where it belongs, maximizes it and checks the
size and span it goes back to were never touched, maximizes the window
behind the extension's back and checks it is taken back, drives the maximize
shortcut, presses the default toggle shortcut to see the terminal come and
go, clicks the panel icon with both buttons to see the primary one
toggles the terminal and the secondary opens the menu with its items,
clicks the switch in it,
asks the window where its actions are and calls `org.gtk.Actions`
there to see the ones the menus offer are published, closes a tab from its
own menu with another one selected to see the clicked one go, changes a keybind
and presses both the new and the old combination, looks for the tab menu's
environment variable in the processes of the terminal, puts another Ghostty in
the place of the first to see it read again, presses the
resize shortcuts bound by default with the terminal hidden, shown and
hidden again, and with another window focused, to see they are only registered
while it has the focus,
overrides the position and checks it beats the Ghostty config and gives it
back, checks the Spanish catalogue survived packing, opens the preferences in
their own process to catch an import or widget API that is not there, checks
they stay above the terminal when it is raised and do not trip autohide,
points the command at a missing binary and
checks the failure is logged rather than thrown, and finally disables the
extension with the terminal hidden and checks the terminal went with it
without being shown again. A screenshot lands under `build/headless/`.

A second script, `test/headless/process.sh`, runs after it with two monitors
and covers what happens around the Ghostty process. It turns another extension
off and checks the terminal and its shell survive, open and hidden. A stand-in
for systemd on the private bus records the scope each terminal is given, and
the one Ghostty asks for the program in it. It opens the terminal at several
moments right after enabling, makes `gresource` slow and then stuck, disables
the extension half way through a launch, and points the command at programs
that are missing or end at once. It also checks that a window dressed as the
preferences is not raised while another process holds the bus name of the
real ones, that resizing leaves the terminal on its monitor, and the opacity,
Escape and animation settings. A local server stands in for
GitHub to announce a release, offer one with a wrong checksum and have GNOME
install a good one. For that one the shell is given a cache in `/dev/shm`,
where that is another filesystem than the checkout, and afterwards no process
may hold a file of the directory the update was unpacked in. It also cancels
an update while a slow stand-in for the tool unpacks, which starts a child to
write into the work directory after the tool is killed, and checks the
directory is gone once the extension loads again. Its log is in
`build/process/`.

The private environment is exported before the session bus starts. That
matters: services the bus activates, dconf above all, inherit it, and
without it sandbox writes would land in your real profile.

The harness needs `dbus-run-session`, a GPU render node, Ghostty,
`gresource` and `wl-clipboard` on the path. The headless seat has no
keyboard, so the harness opens a Mutter RemoteDesktop session with a virtual
keyboard for the run; without one `wl-copy` cannot take focus. It runs the
shell with `--unsafe-mode` so the test can evaluate JavaScript inside it;
that flag is never used for the real session.

The preferences host, `org.gnome.Shell.Extensions`, is started by the
harness rather than left to bus activation, so that a failure to build the
window is caught in its log instead of scrolling past in the terminal. Its
window has no GtkApplication behind it and therefore no application id, so
the harness looks for it by title.

## On the oldest GNOME Shell and Ghostty

```sh
make test/container
```

Runs `make test/headless` in a container with GNOME Shell 50 and Ghostty
1.3, the oldest of each the readme lists, as 50.5 and 1.3.1. CI has no GPU
for the harness and a machine has one version of each, so this is where a
change is tried on them. The first run builds the image, 2.1 GB of Arch
as its package archive had it on one day, and so does the first run after
`test/container/Containerfile` changes.

It needs Podman run by a user in a systemd session, and a render node that
anyone may open, which is how the rules systemd ships leave it. It has only
been tried on a host without SELinux.

Nothing runs systemd in the container. `fake-login.js` stands in for GDM and
logind on its system bus, because the shell builds the lock screen only when
it finds both. The container is given the cgroup namespace of the host,
because GNOME asks systemd for a scope only when it finds itself in a unit
of the user manager, and the second script looks at those scopes. It has no
network.

The tree is copied in without `build/`, `dist/`, `node_modules/`,
`.agents/brain/` and the git directory, so the zip is packed inside, by the
older tools. The logs come back to
`build/container/`. `test/container/run.sh` takes another command to run
there instead:

```sh
test/container/run.sh gnome-shell --version
```

When `shell-version` drops its oldest release, move the date in the
Containerfile to a day on which Arch had the next one.

## Against a published release

```sh
make test/release TAG=v0.3.0
```

`test/headless/release.sh` installs the zip of the latest release in a
headless shell of its own, under a lower `version-name`, and lets it update
itself. The daily check finds the release a minute after it is allowed to
look. Update downloads the zip through GitHub's redirect and compares it
with the checksum in the answer of the API. A second start of the shell on
the same data stands in for the login, and GNOME installs the update there.
The script then checks that what was installed is what the release holds,
that nothing newer is found and that the terminal opens.

It is the only test that talks to GitHub, so it is not part of
`make test/headless`. `TAG` has to be the latest release, since that is the
one the extension is told about. GitHub answers sixty requests an hour from
an address that sends no token, and a run makes three. Its logs are in
`build/release/`.

It needs what the headless tests need, `curl`, and GNOME's Extensions
application or Extension Manager on the machine, since GNOME installs no
update without one of them.

## Manual check in your session

After `make install`, log out and back in, enable the extension and watch
the shell log while toggling:

```sh
journalctl --user -f -o cat /usr/bin/gnome-shell
```
