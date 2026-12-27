// Tells about new releases of the extension and leaves the one that was
// accepted where GNOME Shell keeps its own updates, which it installs before
// loading any extension at the next login. See ADR 0015.

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Soup from 'gi://Soup?version=3.0';

import * as Config from 'resource:///org/gnome/shell/misc/config.js';
import {ExtensionType} from 'resource:///org/gnome/shell/misc/extensionUtils.js';
import * as FileUtils from 'resource:///org/gnome/shell/misc/fileUtils.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as MessageTray from 'resource:///org/gnome/shell/ui/messageTray.js';
import {gettext as _} from 'resource:///org/gnome/shell/extensions/extension.js';

import {checkDelay, isNewer, readRelease, supportsShell} from './releases.js';

const REPOSITORY = 'gnacho/droptty';
const RELEASE_PAGE = `https://github.com/${REPOSITORY}/releases/latest`;

// After a check that failed, for want of a network as a rule.
const RETRY_DELAY = 60 * 60;

// The directory an update is prepared in, named after a random UUID.
const WORK_DIR = new RegExp('^droptty-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}' +
    '-[0-9a-f]{4}-[0-9a-f]{12}$');

// Something the tool that unpacks an update started can go on writing into
// the work directory after it was removed, when the update was cancelled.
// What such an update left is removed the next time the extension loads.
export function sweepWork() {
    const base = Gio.File.new_for_path(global.userdatadir);
    const stale = [];
    let iter = null;
    try {
        iter = base.enumerate_children('standard::name,standard::type',
            Gio.FileQueryInfoFlags.NONE, null);
        let info;
        while ((info = iter.next_file(null))) {
            if (info.get_file_type() === Gio.FileType.DIRECTORY && WORK_DIR.test(info.get_name()))
                stale.push(info.get_name());
        }
    } catch {
        return;
    } finally {
        if (iter) {
            try {
                iter.close(null);
            } catch {
                // Gone already while reading it.
            }
        }
    }
    for (const name of stale) {
        try {
            FileUtils.recursivelyDeleteDir(base.get_child(name), true);
        } catch {
            // Gone already, or something in it that is not ours. If it is
            // still there, the next load tries again.
        }
    }
}

export class Updater {
    constructor({settings, uuid, version}) {
        Gio._promisify(Gio.Subprocess.prototype, 'wait_check_async');
        Gio._promisify(Soup.Session.prototype, 'send_and_read_async');
        this._settings = settings;
        this._uuid = uuid;
        this._version = version;
        this._latest = `https://api.github.com/repos/${REPOSITORY}/releases/latest`;
        this._downloads = `https://github.com/${REPOSITORY}/releases/download/`;
        this._session = new Soup.Session({user_agent: 'droptty', timeout: 30});
        this._cancellable = new Gio.Cancellable();
        this._notification = null;
        this._destroyId = 0;
        this._timer = 0;
        this._busy = false;
        this._manual = false;
        this._asking = false;
        this._changedId = settings.connect('changed::update-check', () => this._onSwitched());
        this._checks = settings.get_boolean('update-check');
        this._schedule();
        if (!this._checks && !settings.get_boolean('update-check-asked'))
            this._ask();
    }

    // Asked for by hand, so it always ends in an answer.
    checkNow() {
        this._manual = true;
        this._check().catch(logError);
    }

    // The switch in the preferences answers the question as well. GSettings
    // also reports every key as changed when another write lands while it
    // starts to listen, as the shell's own does on enabling, and that is
    // nobody's answer.
    _onSwitched() {
        const checks = this._settings.get_boolean('update-check');
        if (checks === this._checks)
            return;
        this._checks = checks;
        this._settings.set_boolean('update-check-asked', true);
        if (this._asking)
            this._clearNotification();
        this._schedule();
    }

    _schedule(delay = checkDelay(this._settings.get_int64('update-last-check'), this._now())) {
        this._unschedule();
        if (!this._settings.get_boolean('update-check'))
            return;
        this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, delay, () => {
            this._timer = 0;
            this._check().catch(logError);
            return GLib.SOURCE_REMOVE;
        });
    }

    _unschedule() {
        if (this._timer)
            GLib.Source.remove(this._timer);
        this._timer = 0;
    }

    _now() {
        return Math.floor(GLib.get_real_time() / GLib.USEC_PER_SEC);
    }

    // Checking is a connection nobody asked for, so the first one waits for a
    // yes. Closing the notification is a no.
    _ask() {
        const asked = () => this._settings.set_boolean('update-check-asked', true);
        this._notify({
            title: _('Check for new versions of the drop-down terminal?'),
            body: _('Once a day it can ask GitHub for the latest release. Nothing is installed without asking.'),
            actions: [
                [_('Check daily'), () => this._settings.set_boolean('update-check', true)],
                [_('No'), asked],
            ],
            onClosed: asked,
        });
        this._asking = true;
    }

    // Pressing the button during a check is answered when that one ends.
    async _check() {
        if (this._busy)
            return;
        this._busy = true;
        let retry;
        const cancellable = this._cancellable;
        try {
            const answer = await this._get(this._latest, cancellable);
            const release = readRelease(JSON.parse(new TextDecoder().decode(answer.get_data())), {
                asset: `${this._uuid}.shell-extension.zip`, downloads: this._downloads,
            });
            if (!release)
                throw new Error('GitHub: no release in the answer');
            this._settings.set_int64('update-last-check', this._now());
            this._announce(release, this._manual);
        } catch (e) {
            if (cancellable.is_cancelled())
                return;
            retry = RETRY_DELAY;
            console.warn(`${this._uuid}: could not check for a new version: ${e.message}`);
            if (this._manual)
                this._notify({title: _('Could not check for new versions'), body: e.message});
        } finally {
            this._busy = false;
            this._manual = false;
            if (!cancellable.is_cancelled())
                this._schedule(retry);
        }
    }

    _announce(release, manual) {
        if (!isNewer(release.version, this._version)) {
            if (manual) {
                this._notify({
                    title: _('The drop-down terminal is up to date'),
                    body: _('Version %s').replace('%s', this._version),
                });
            }
            return;
        }
        if (this._stagedVersion() === release.version) {
            if (manual)
                this._notifyReady(release);
            return;
        }
        // A release without its package yet is news tomorrow.
        if (!manual && (!release.url || this._settings.get_string('update-dismissed') === release.version))
            return;
        const actions = [[_('What is new'), () => this._openPage()]];
        // GNOME installs updates only over a copy in the user's directory,
        // and only with an application that manages extensions. Elsewhere
        // the page is all there is to offer.
        const manager = Main.extensionManager;
        const own = release.url && manager.lookup(this._uuid)?.type === ExtensionType.PER_USER;
        let body = _('You have version %s.');
        if (own && manager.updatesSupported) {
            actions.unshift([_('Update'), () => this._update(release).catch(logError)]);
            body = _('You have version %s. The new one loads the next time you log in.');
        } else if (own && global.settings.get_boolean('allow-extension-installation')) {
            // Allowed and still not done leaves the application as what is
            // missing, which is how Ubuntu comes.
            // Translators: Extensions is the name of an application of GNOME.
            body = _('You have version %s. Install the GNOME Extensions app to update from here.');
        }
        this._notify({
            title: _('Version %s of the drop-down terminal is out').replace('%s', release.version),
            body: body.replace('%s', this._version),
            actions,
            onClosed: () => this._settings.set_string('update-dismissed', release.version),
        });
    }

    async _update(release) {
        const cancellable = this._cancellable;
        let work = null;
        try {
            const bytes = await this._get(release.url, cancellable);
            if (GLib.compute_checksum_for_bytes(GLib.ChecksumType.SHA256, bytes) !== release.sha256)
                throw new Error(_('The download does not match its checksum.'));
            // On the same disk as its destination, so it can be moved there
            // in one step.
            work = Gio.File.new_for_path(GLib.build_filenamev(
                [global.userdatadir, `droptty-${GLib.uuid_string_random()}`]));
            GLib.mkdir_with_parents(work.get_path(), 0o700);
            const zip = work.get_child('update.zip');
            zip.replace_contents(bytes.get_data(), null, false, Gio.FileCreateFlags.PRIVATE, null);
            await this._unpack(zip, work, cancellable);
            this._stage(work.resolve_relative_path(`gnome-shell/extensions/${this._uuid}`), release);
            this._notifyReady(release);
        } catch (e) {
            if (cancellable.is_cancelled())
                return;
            console.warn(`${this._uuid}: could not update: ${e.message}`);
            this._notify({
                title: _('The drop-down terminal was not updated'),
                body: e.message,
                actions: [[_('Open the download page'), () => this._openPage()]],
            });
        } finally {
            if (work) {
                try {
                    FileUtils.recursivelyDeleteDir(work, true);
                } catch {
                    // Gone already: a later load removed what was left.
                }
            }
        }
    }

    // GNOME's own installer, pointed at the work directory: it checks the
    // package and compiles its settings schema.
    async _unpack(zip, work, cancellable) {
        const launcher = new Gio.SubprocessLauncher({flags: Gio.SubprocessFlags.STDERR_SILENCE});
        launcher.setenv('XDG_DATA_HOME', work.get_path(), true);
        // It unpacks in the cache and moves the result from there, which it
        // cannot do from one filesystem to another.
        launcher.setenv('XDG_CACHE_HOME', work.get_path(), true);
        // With gvfs, GIO tells a daemon of every file it moves, and the daemon
        // keeps its notes in the data directory: here that is the work
        // directory, where they can arrive while it is being removed.
        launcher.setenv('GIO_USE_VFS', 'local', true);
        const proc = launcher.spawnv(['gnome-extensions', 'install', '--force', zip.get_path()]);
        try {
            await proc.wait_check_async(cancellable);
        } catch (e) {
            proc.force_exit();
            // The work directory goes as soon as this returns. A tool still
            // there can write into it again, so wait for it to be gone.
            try {
                await proc.wait_check_async(null);
            } catch {
                // It was killed, as it was asked to be.
            }
            throw e;
        }
    }

    _stage(unpacked, release) {
        const metadata = this._metadataIn(unpacked);
        if (metadata?.['version-name'] !== release.version)
            throw new Error(_('The download is not the version it says it is.'));
        // GNOME would not load it, and nothing would be left to update it.
        if (!supportsShell(metadata['shell-version'], Config.PACKAGE_VERSION))
            throw new Error(_('It does not support this version of GNOME.'));
        const staged = this._stagedDir();
        if (staged.query_exists(null))
            FileUtils.recursivelyDeleteDir(staged, true);
        GLib.mkdir_with_parents(staged.get_parent().get_path(), 0o755);
        unpacked.move(staged, Gio.FileCopyFlags.NO_FALLBACK_FOR_MOVE, null, null);
    }

    _stagedDir() {
        return Gio.File.new_for_path(
            GLib.build_filenamev([global.userdatadir, 'extension-updates', this._uuid]));
    }

    _stagedVersion() {
        return this._metadataIn(this._stagedDir())?.['version-name'];
    }

    _metadataIn(dir) {
        try {
            const [, contents] = dir.get_child('metadata.json').load_contents(null);
            return JSON.parse(new TextDecoder().decode(contents));
        } catch {
            return null;
        }
    }

    async _get(url, cancellable) {
        const message = Soup.Message.new('GET', url);
        const bytes = await this._session.send_and_read_async(message, GLib.PRIORITY_DEFAULT, cancellable);
        if (message.status_code !== Soup.Status.OK)
            throw new Error(`GitHub: ${message.status_code} ${message.reason_phrase ?? ''}`.trim());
        return bytes;
    }

    _openPage() {
        Gio.AppInfo.launch_default_for_uri(RELEASE_PAGE, global.create_app_launch_context(0, -1));
    }

    _notifyReady(release) {
        this._notify({
            title: _('Version %s is ready').replace('%s', release.version),
            body: _('It loads the next time you log in.'),
        });
    }

    // One at a time. `onClosed` runs when the user closed it without choosing
    // anything, and not when a screen lock takes it away with the extension.
    _notify({title, body, actions = [], onClosed = null}) {
        this._clearNotification();
        const source = MessageTray.getSystemSource();
        const notification = new MessageTray.Notification({source, title, body, isTransient: actions.length === 0});
        for (const [label, callback] of actions) {
            notification.addAction(label, () => {
                // The shell destroys it once this is done.
                this._forgetNotification();
                callback();
            });
        }
        this._notification = notification;
        this._destroyId = notification.connect('destroy', (_notification, reason) => {
            this._forgetNotification();
            if (reason === MessageTray.NotificationDestroyedReason.DISMISSED)
                onClosed?.();
        });
        source.addNotification(notification);
    }

    _forgetNotification() {
        this._notification?.disconnect(this._destroyId);
        this._notification = null;
        this._destroyId = 0;
        this._asking = false;
    }

    _clearNotification() {
        const notification = this._notification;
        this._forgetNotification();
        notification?.destroy();
    }

    destroy() {
        this._unschedule();
        this._cancellable.cancel();
        this._session.abort();
        this._settings.disconnect(this._changedId);
        this._clearNotification();
        this._session = null;
        this._settings = null;
    }
}
