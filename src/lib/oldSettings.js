// What 0.2.5 and earlier saved, under the name the project had then. No GNOME
// imports, unit tested.

import {TOGGLE, TOGGLE_MAXIMIZE, SIZE_INC, SIZE_DEC} from './shortcuts.js';

export const OLD_SCHEMA = 'org.gnome.shell.extensions.ghostty-quick-terminal';

export const CARRIED_OVER = 'carried-over';

// The shortcuts had no prefix then.
const NEW_NAMES = {
    'toggle': TOGGLE,
    'toggle-maximize': TOGGLE_MAXIMIZE,
    'size-inc': SIZE_INC,
    'size-dec': SIZE_DEC,
};

// Copies what was set there, once. The old values are left where they are,
// since an extension with the old schema keeps its settings in the same place.
// `open` returns the settings under the old schema and is only called the
// first time.
export function carryOver(settings, open) {
    if (settings.get_boolean(CARRIED_OVER))
        return;
    const old = open();
    for (const key of old.settings_schema.list_keys()) {
        const value = old.get_user_value(key);
        const name = NEW_NAMES[key] ?? key;
        if (value !== null && settings.get_user_value(name) === null)
            settings.set_value(name, value);
    }
    settings.set_boolean(CARRIED_OVER, true);
}

// What a reset of the settings leaves alone: the marks of what already
// happened, not the choices. Resetting the 0.2.5 mark would carry the old
// values over again on the next start, and the update marks let the running
// updater read a change of its switch as the answer to its question.
const MARKS = [CARRIED_OVER, 'update-check-asked', 'update-last-check', 'update-dismissed'];

// The keys a reset of the settings touches: every one of the schema that is
// not a mark.
export function keysToReset(keys) {
    return keys.filter(key => !MARKS.includes(key));
}
