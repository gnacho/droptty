// Stands in for the user's systemd on the private bus of the harness, which
// has none, and writes down the scopes it is asked for. Usage:
// gjs -m fake-systemd.js <log file>
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import System from 'system';

const [log] = System.programArgs;
const INTERFACE = `
<node>
  <interface name="org.freedesktop.systemd1.Manager">
    <method name="StartTransientUnit">
      <arg type="s" direction="in"/>
      <arg type="s" direction="in"/>
      <arg type="a(sv)" direction="in"/>
      <arg type="a(sa(sv))" direction="in"/>
      <arg type="o" direction="out"/>
    </method>
  </interface>
</node>`;

function isAlive(pid) {
    try {
        const [, stat] = GLib.file_get_contents(`/proc/${pid}/stat`);
        return !new TextDecoder().decode(stat).includes(') Z ');
    } catch {
        return false;
    }
}

const manager = Gio.DBusExportedObject.wrapJSObject(INTERFACE, {
    StartTransientUnit(name, _mode, properties) {
        const pids = properties.filter(([key]) => key === 'PIDs')
            .flatMap(([, value]) => value.deepUnpack());
        // Late enough for a process that ends at once to be gone, which the
        // real one answers with this error.
        GLib.usleep(100000);
        if (!pids.every(isAlive)) {
            throw new GLib.Error(Gio.DBusError, Gio.DBusError.UNIX_PROCESS_ID_UNKNOWN,
                'No such process');
        }
        const stream = Gio.File.new_for_path(log).append_to(Gio.FileCreateFlags.NONE, null);
        stream.write_all(new TextEncoder().encode(`${name} ${pids.join(',')}\n`), null);
        stream.close(null);
        return '/org/freedesktop/systemd1/job/1';
    },
});
manager.export(Gio.DBus.session, '/org/freedesktop/systemd1');
Gio.bus_own_name_on_connection(Gio.DBus.session, 'org.freedesktop.systemd1',
    Gio.BusNameOwnerFlags.NONE, null, null);
new GLib.MainLoop(null, false).run();
