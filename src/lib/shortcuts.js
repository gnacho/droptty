// The shortcuts the shell answers to. Mutter keeps one handler per name for
// every extension together, and the name is the settings key, hence the
// prefix. No GNOME imports, unit tested.

export const TOGGLE = 'quick-terminal-toggle';
export const TOGGLE_MAXIMIZE = 'quick-terminal-toggle-maximize';
export const SIZE_INC = 'quick-terminal-size-inc';
export const SIZE_DEC = 'quick-terminal-size-dec';
export const OPACITY_INC = 'quick-terminal-opacity-inc';
export const OPACITY_DEC = 'quick-terminal-opacity-dec';
export const HIDE = 'quick-terminal-hide';

const OLD_NAMES = {
    'toggle': TOGGLE,
    'toggle-maximize': TOGGLE_MAXIMIZE,
    'size-inc': SIZE_INC,
    'size-dec': SIZE_DEC,
};

// Carries over what was set under the names used up to 0.2.5. An old key is
// reset once read, so a later change to the new one is never undone.
export function migrateShortcuts(settings) {
    for (const [old, name] of Object.entries(OLD_NAMES)) {
        const value = settings.get_user_value(old);
        if (value === null)
            continue;
        if (settings.get_user_value(name) === null)
            settings.set_value(name, value);
        settings.reset(old);
    }
}
