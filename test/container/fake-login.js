// Stands in for GDM and logind on the system bus of a container that runs
// neither. GNOME Shell only builds its lock screen when it finds both, and the
// harness locks the screen. Run as root, after the bus: gjs -m fake-login.js
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

const FDList = Gio.UnixFDList ?? (await import('gi://GioUnix')).default.FDList;

const SESSION_ID = '1';
const SESSION_PATH = '/org/freedesktop/login1/session/_31';
const USER_PATH = '/org/freedesktop/login1/user/_1000';

const GDM = `
<node>
  <interface name="org.gnome.DisplayManager.Manager">
    <method name="RegisterDisplay">
      <arg type="a{ss}" direction="in"/>
    </method>
    <method name="RegisterSession">
      <arg type="a{sv}" direction="in"/>
    </method>
    <property name="Version" type="s" access="read"/>
  </interface>
</node>`;

const MANAGER = `
<node>
  <interface name="org.freedesktop.login1.Manager">
    <method name="Inhibit">
      <arg type="s" direction="in"/>
      <arg type="s" direction="in"/>
      <arg type="s" direction="in"/>
      <arg type="s" direction="in"/>
      <arg type="h" direction="out"/>
    </method>
    <method name="GetSession">
      <arg type="s" direction="in"/>
      <arg type="o" direction="out"/>
    </method>
    <method name="GetUser">
      <arg type="u" direction="in"/>
      <arg type="o" direction="out"/>
    </method>
    <method name="ListSessions">
      <arg type="a(susso)" direction="out"/>
    </method>
    <method name="CanRebootToBootLoaderMenu">
      <arg type="s" direction="out"/>
    </method>
    <method name="SetRebootToBootLoaderMenu">
      <arg type="t" direction="in"/>
    </method>
    <signal name="PrepareForSleep">
      <arg type="b"/>
    </signal>
    <signal name="SessionRemoved">
      <arg type="s"/>
      <arg type="o"/>
    </signal>
  </interface>
</node>`;

const SESSION = `
<node>
  <interface name="org.freedesktop.login1.Session">
    <signal name="Lock"/>
    <signal name="Unlock"/>
    <property name="Active" type="b" access="read"/>
    <property name="Class" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Name" type="s" access="read"/>
    <property name="Remote" type="b" access="read"/>
    <property name="State" type="s" access="read"/>
    <property name="Type" type="s" access="read"/>
    <property name="LockedHint" type="b" access="read"/>
    <method name="SetLockedHint">
      <arg type="b" direction="in"/>
    </method>
  </interface>
</node>`;

const USER = `
<node>
  <interface name="org.freedesktop.login1.User">
    <property name="Display" type="(so)" access="read"/>
    <property name="IdleHint" type="b" access="read"/>
    <property name="Sessions" type="a(so)" access="read"/>
    <property name="State" type="s" access="read"/>
  </interface>
</node>`;

const bus = Gio.DBus.system;

function serve(xml, implementation, ...paths) {
    return paths.map(path => {
        const object = Gio.DBusExportedObject.wrapJSObject(xml, implementation);
        object.export(bus, path);
        return object;
    });
}

serve(GDM, {
    Version: '50.0',
    RegisterDisplay() {},
    RegisterSession() {},
}, '/org/gnome/DisplayManager/Manager');

serve(MANAGER, {
    // The caller gets a real descriptor to hold, as logind would give it.
    InhibitAsync(_parameters, invocation) {
        const [fd, name] = GLib.file_open_tmp('inhibit-XXXXXX');
        GLib.unlink(name);
        const fds = new FDList();
        const handle = fds.append(fd);
        GLib.close(fd);
        invocation.return_value_with_unix_fd_list(new GLib.Variant('(h)', [handle]), fds);
    },
    GetSession() {
        return SESSION_PATH;
    },
    GetUser() {
        return USER_PATH;
    },
    ListSessions() {
        return [[SESSION_ID, 1000, 'tester', 'seat0', SESSION_PATH]];
    },
    CanRebootToBootLoaderMenu() {
        return 'no';
    },
    SetRebootToBootLoaderMenu() {},
}, '/org/freedesktop/login1');

const sessions = [];
const session = {
    Active: true,
    Class: 'user',
    Id: SESSION_ID,
    Name: 'tester',
    Remote: false,
    State: 'active',
    Type: 'wayland',
    LockedHint: false,
    SetLockedHint(locked) {
        this.LockedHint = locked;
        print(`LockedHint=${locked}`);
        for (const object of sessions)
            object.emit_property_changed('LockedHint', GLib.Variant.new_boolean(locked));
    },
};
sessions.push(...serve(SESSION, session, SESSION_PATH, '/org/freedesktop/login1/session/auto'));

serve(USER, {
    Display: new GLib.Variant('(so)', [SESSION_ID, SESSION_PATH]),
    IdleHint: false,
    Sessions: [[SESSION_ID, SESSION_PATH]],
    State: 'active',
}, USER_PATH, '/org/freedesktop/login1/user/self');

for (const name of ['org.freedesktop.login1', 'org.gnome.DisplayManager']) {
    Gio.bus_own_name_on_connection(bus, name, Gio.BusNameOwnerFlags.NONE,
        () => print(`owns ${name}`), () => printerr(`lost ${name}`));
}
new GLib.MainLoop(null, false).run();
