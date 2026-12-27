// The text the About page puts on the clipboard for a bug report. No GNOME
// imports, unit tested.

// `facts` carries what the page could read: `version` of the extension,
// `shell` of GNOME Shell, `ghostty` and `ghosttyPath`, `extensionPath`,
// `home` to show the paths under it as `~`, and `settings`, the values that
// differ from the default, by key. The labels go through the translation
// function that comes in, since a report is pasted into an issue and is
// written in whatever language the person uses.
export function formatBugReport(facts, translate = text => text) {
    const shorten = path => {
        if (!facts.home || !path)
            return path;
        if (path === facts.home)
            return '~';
        return path.startsWith(`${facts.home}/`) ? `~${path.slice(facts.home.length)}` : path;
    };
    const lines = [];
    if (facts.version)
        lines.push(`Droptty: ${facts.version}`);
    if (facts.shell)
        lines.push(`GNOME Shell: ${facts.shell}`);
    const ghostty = facts.ghostty || translate(facts.ghosttyPath ? 'no answer' : 'not found');
    lines.push(`Ghostty: ${ghostty}${facts.ghosttyPath ? ` (${shorten(facts.ghosttyPath)})` : ''}`);
    if (facts.extensionPath)
        lines.push(`${translate('Extension')}: ${shorten(facts.extensionPath)}`);
    const keys = Object.keys(facts.settings ?? {}).sort();
    if (keys.length) {
        lines.push(translate('Settings changed from the default:'));
        for (const key of keys)
            lines.push(`  ${key}=${facts.settings[key]}`);
    }
    return lines.join('\n');
}
