// Moves the terminal out of GNOME Shell's own systemd unit. What the shell
// spawns stays in its cgroup, and that unit stops as a whole when something
// in it is killed for running out of memory, so a build in the terminal could
// take the session down with it. GNOME Shell gives the applications it
// launches the same scope, through the same call. See ADR 0013.

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GnomeDesktop from 'gi://GnomeDesktop';

export function moveToScope(name, pid) {
    GnomeDesktop.start_systemd_scope(name, pid, null, null, null, (_source, result) => {
        try {
            GnomeDesktop.start_systemd_scope_finish(result);
        } catch (e) {
            // A Ghostty that ended at once is reported by the terminal.
            if (e instanceof GLib.Error && e.matches(Gio.DBusError, Gio.DBusError.UNIX_PROCESS_ID_UNKNOWN))
                return;
            console.warn(`${name}: the terminal stays in the shell's systemd unit: ${e.message}`);
        }
    });
}
