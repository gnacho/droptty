// Reading GitHub's answer about the latest release. No GNOME imports, unit
// tested.

const CHECK_INTERVAL = 24 * 60 * 60;
// Lets a session finish starting before anything is asked.
const FIRST_DELAY = 60;

function parts(version) {
    return /^\d+(\.\d+)*$/.test(version) ? version.split('.').map(Number) : null;
}

// Anything that is not plain numbers, a pre-release for one, is never newer.
export function isNewer(version, current) {
    const a = parts(version);
    const b = parts(current);
    if (!a || !b)
        return false;
    for (let i = 0; i < Math.max(a.length, b.length); i++) {
        const difference = (a[i] ?? 0) - (b[i] ?? 0);
        if (difference !== 0)
            return difference > 0;
    }
    return false;
}

// The parts of a release worth keeping, or null when it is not one. `url` is
// null without a package that can be checked and comes from where it should,
// as in the minutes between a release and the upload of its files.
export function readRelease(release, {asset, downloads}) {
    if (typeof release?.tag_name !== 'string')
        return null;
    const version = release.tag_name.replace(/^v/, '');
    const found = release.assets?.find(({name}) => name === asset);
    const sha256 = /^sha256:([0-9a-f]{64})$/.exec(found?.digest ?? '')?.[1];
    const url = found?.browser_download_url;
    if (!sha256 || !url?.startsWith(downloads))
        return {version, url: null, sha256: null};
    return {version, url, sha256};
}

// Whether GNOME Shell would load an extension that lists these versions. The
// list names a whole release, `51`, or one of its updates, `51.2`.
export function supportsShell(versions, running) {
    const [major, minor] = running.split('.');
    return Array.isArray(versions) && versions.some(v => v === major || v === `${major}.${minor}`);
}

// Seconds until the next check. A clock that was set back does not put it off
// for longer than one interval.
export function checkDelay(last, now) {
    const elapsed = now - last;
    if (elapsed < 0 || elapsed >= CHECK_INTERVAL)
        return FIRST_DELAY;
    return Math.max(FIRST_DELAY, CHECK_INTERVAL - elapsed);
}
