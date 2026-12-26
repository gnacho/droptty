// Keeps the preferences in front of the terminal they change. The terminal
// sits above other windows, so a tall one covers them. A transient would
// settle it, but the preferences are opened by GNOME in a process that knows
// nothing about Ghostty's window, so it is done with the stacking instead.

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

// Every extension's preferences come from this one application, so the title,
// which is the extension name, tells them apart.
const PREFS_WM_CLASS = 'org.gnome.Shell.Extensions';

// The bus name that application owns. Class and title are whatever a window
// says they are, and being taken for this one means being put above the
// terminal and given the keyboard, so the process has to match as well.
const PREFS_BUS_NAME = 'org.gnome.Shell.Extensions';

export class PrefsWindow {
    constructor({title, terminal}) {
        this._title = title;
        this._terminal = terminal;
        this._window = null;
        this._unmanagedId = 0;
        this._raisedOver = null;
        this._raisedId = 0;
        this._hostPid = 0;
        // Mapped before its process was known.
        this._early = null;
        this._cancellable = new Gio.Cancellable();
        this._mapId = global.window_manager.connect('map',
            (_wm, actor) => this._onMap(actor.meta_window));
        this._nameId = Gio.bus_watch_name(Gio.BusType.SESSION, PREFS_BUS_NAME,
            Gio.BusNameWatcherFlags.NONE,
            (_connection, _name, owner) => this._readHost(owner),
            () => {
                this._hostPid = 0;
            });
    }

    matches(window) {
        return this._looksRight(window) && this._hostPid > 0 && window.get_pid() === this._hostPid;
    }

    _looksRight(window) {
        return window?.get_wm_class() === PREFS_WM_CLASS && window.get_title() === this._title;
    }

    _onMap(window) {
        if (this._hostPid === 0 && this._looksRight(window)) {
            this._early = window;
            return;
        }
        // Opened from the terminal's own menu, the dialog comes without the
        // token that would let it take the keyboard.
        if (this._adopt(window) && this._terminal.visible)
            this._window.activate(global.get_current_time());
    }

    _readHost(owner) {
        Gio.DBus.session.call('org.freedesktop.DBus', '/org/freedesktop/DBus',
            'org.freedesktop.DBus', 'GetConnectionUnixProcessID',
            new GLib.Variant('(s)', [owner]), new GLib.VariantType('(u)'),
            Gio.DBusCallFlags.NONE, -1, this._cancellable, (connection, result) => {
                let pid;
                try {
                    [pid] = connection.call_finish(result).deepUnpack();
                } catch {
                    // Gone again, or this was torn down: nothing to match.
                    return;
                }
                this._hostPid = pid;
                const early = this._early;
                this._early = null;
                for (const {meta_window: window} of global.get_window_actors()) {
                    if (window === early)
                        this._onMap(window);
                    else
                        this._adopt(window);
                }
            });
    }

    _adopt(window) {
        if (this._window || !this.matches(window))
            return false;
        this._window = window;
        this._unmanagedId = window.connect('unmanaged', () => this._release());
        this.sync();
        return true;
    }

    _release() {
        this._unwatchTerminal();
        this._window?.disconnect(this._unmanagedId);
        this._unmanagedId = 0;
        this._window = null;
    }

    _unwatchTerminal() {
        this._raisedOver?.disconnect(this._raisedId);
        this._raisedOver = null;
        this._raisedId = 0;
    }

    // Above only while there is a terminal to be above of. The rest of the
    // time this is a window like any other.
    sync() {
        this._unwatchTerminal();
        if (!this._window)
            return;
        const terminal = this._terminal.visible ? this._terminal.window : null;
        if (!terminal) {
            if (this._window.above)
                this._window.unmake_above();
            return;
        }
        // Both share a layer from here on, and a click on the terminal
        // raises it within that layer.
        this._raisedOver = terminal;
        this._raisedId = terminal.connect('raised', () => this._window?.raise());
        if (!this._window.above)
            this._window.make_above();
        this._window.raise();
    }

    destroy() {
        global.window_manager.disconnect(this._mapId);
        Gio.bus_unwatch_name(this._nameId);
        this._cancellable.cancel();
        this._early = null;
        const window = this._window;
        this._release();
        if (window?.above)
            window.unmake_above();
    }
}
