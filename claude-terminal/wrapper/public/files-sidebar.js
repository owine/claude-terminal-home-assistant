'use strict';

// Files sidebar helpers - pure logic (no DOM, no fetch). Shipped to the
// browser (attaches to window.FilesSidebar) AND required by the Node test
// harness (module.exports). The DOM wiring is files-sidebar-ui.js.
(function (root) {
    // Characters a POSIX shell gives no special meaning anywhere in a word that
    // starts with '/'. A path made only of these, '/' first, is typed as-is.
    // The leading '/' is required: zsh's EQUALS option expands a leading '='
    // (=ls is /bin/ls), and a leading '-' or '%' is an option or a job.
    const SAFE_WORD = /^\/[A-Za-z0-9_/.,:@%+=-]*$/;
    // C0 and C1 controls and DEL. Typed raw, these would be keystrokes (a
    // newline is Enter) or escape sequences when echoed back.
    // eslint-disable-next-line no-control-regex
    const CONTROL = /[\x00-\x1f\x7f-\x9f]/;

    /**
     * Quote a path for a shell prompt so it arrives as one word and nothing in
     * it is interpreted: single quotes normally, ANSI-C $'...' when the name
     * holds control characters, so those are typed as escapes and never as
     * keystrokes.
     */
    function shellQuote(p) {
        const s = String(p);
        if (s === '') return "''";
        if (SAFE_WORD.test(s)) return s;
        if (!CONTROL.test(s)) return "'" + s.replace(/'/g, "'\\''") + "'";
        let out = "$'";
        for (const ch of s) {
            const code = ch.codePointAt(0);
            if (ch === '\\') out += '\\\\';
            else if (ch === "'") out += "\\'";
            else if (code < 0x20 || code === 0x7f) out += '\\x' + code.toString(16).padStart(2, '0');
            else if (code >= 0x80 && code <= 0x9f) out += '\\u' + code.toString(16).padStart(4, '0');
            else out += ch;
        }
        return out + "'";
    }

    function formatSize(bytes) {
        if (typeof bytes !== 'number' || !Number.isFinite(bytes)) return '';
        if (bytes < 1024) return bytes + ' B';
        if (bytes < 1024 * 1024) return (bytes / 1024).toFixed(1) + ' KB';
        return (bytes / 1024 / 1024).toFixed(1) + ' MB';
    }

    function formatAgo(mtime, now) {
        const seconds = Math.max(0, ((now === undefined ? Date.now() : now) - mtime) / 1000);
        if (seconds < 60) return 'just now';
        if (seconds < 3600) return Math.floor(seconds / 60) + ' min ago';
        if (seconds < 86400) return Math.floor(seconds / 3600) + ' h ago';
        return Math.floor(seconds / 86400) + ' d ago';
    }

    // Sidebar width bounds. The terminal always keeps MIN_TERMINAL px.
    const DEFAULT_WIDTH = 300;
    const MIN_WIDTH = 180;
    const MAX_WIDTH = 800;
    const MIN_TERMINAL = 200;

    /** Clamp a requested width (e.g. from localStorage) to what fits. */
    function clampWidth(width, viewportWidth) {
        const n = Number(width);
        const wanted = Number.isFinite(n) && n > 0 ? n : DEFAULT_WIDTH;
        const max = Math.max(MIN_WIDTH, Math.min(MAX_WIDTH, (Number(viewportWidth) || Infinity) - MIN_TERMINAL));
        return Math.round(Math.min(Math.max(wanted, MIN_WIDTH), max));
    }

    /** Path relative to the root for display, or the path itself if outside. */
    function relativeTo(rootPath, p) {
        if (rootPath && p.startsWith(rootPath + '/')) return p.slice(rootPath.length + 1);
        return p;
    }

    /**
     * URL of a file download, or of a folder's zip. Relative, so under
     * ingress it resolves below /api/hassio_ingress/<token>/; a leading slash
     * would leave the add-on. `check` asks for the zip's plan as JSON instead
     * of the zip. `protectedOn` adds protected=1 to single files only: a zip
     * never holds protected files, so the flag would mean nothing there.
     * `base` is the view's API base (see apiBase), api/files by default.
     */
    function downloadUrl(p, { zip = false, check = false, protectedOn = false, base = 'api/files' } = {}) {
        let url = base + (zip ? '/download-zip' : '/download') + '?path=' + encodeURIComponent(p);
        if (zip && check) url += '&check=1';
        if (!zip && protectedOn) url += '&protected=1';
        return url;
    }

    // Extensions the preview shows as an image, plays as audio or video, or
    // lists as an archive, and the most bytes it loads of one image. The
    // server (files-download.js, files-archive.js) decides; these only spare
    // a request that would be refused, and test/files-view.test.js holds
    // them in step.
    const IMAGE_EXTENSIONS = Object.freeze(['png', 'jpg', 'jpeg', 'gif', 'webp', 'avif', 'bmp', 'ico', 'svg']);
    const AUDIO_EXTENSIONS = Object.freeze(['mp3', 'm4a', 'aac', 'ogg', 'oga', 'opus', 'wav', 'flac']);
    const VIDEO_EXTENSIONS = Object.freeze(['mp4', 'm4v', 'webm', 'mov']);
    const MAX_VIEW_BYTES = 25 * 1024 * 1024;
    // Zip files under other names, and compressed tars: files-archive.js's
    // ZIP_EXTENSIONS and TAR_SUFFIXES.
    const ZIP_EXTENSIONS = Object.freeze([
        'zip', 'whl', 'jar', 'apk', 'epub', 'xpi', 'nupkg',
        'docx', 'xlsx', 'pptx', 'odt', 'ods', 'odp',
    ]);
    const TAR_NAME = /\.(tar|tgz|tzst|tar\.gz|tar\.zst|tar\.br)$/;

    /**
     * How the preview shows a path, by its name: 'image', 'audio', 'video',
     * 'archive' (a zip or one under another name, a tar, plain or
     * compressed), or null for text.
     */
    function previewKind(p) {
        const lower = String(p).toLowerCase();
        if (TAR_NAME.test(lower)) return 'archive';
        const match = /\.([a-z0-9]+)$/.exec(lower);
        if (!match) return null;
        if (ZIP_EXTENSIONS.includes(match[1])) return 'archive';
        if (IMAGE_EXTENSIONS.includes(match[1])) return 'image';
        if (AUDIO_EXTENSIONS.includes(match[1])) return 'audio';
        if (VIDEO_EXTENSIONS.includes(match[1])) return 'video';
        return null;
    }

    /** Whether the preview shows this path as an image, by its extension. */
    function isImagePath(p) {
        return previewKind(p) === 'image';
    }

    /**
     * URL of a file for the preview's <img>, <audio> or <video>: the file
     * inline, with its type. Relative and encoded like downloadUrl, and
     * protected=1 likewise only with `protectedOn`.
     */
    function viewUrl(p, { protectedOn = false, base = 'api/files' } = {}) {
        return base + '/view?path=' + encodeURIComponent(p) + (protectedOn ? '&protected=1' : '');
    }

    /**
     * URL of an archive's listing, as viewUrl. With `entry`, the listing of
     * the archive stored under that name inside it (a plain tar only).
     */
    function archiveUrl(p, { protectedOn = false, base = 'api/files', entry = null } = {}) {
        return base + '/archive?path=' + encodeURIComponent(p)
            + (entry !== null ? '&entry=' + encodeURIComponent(entry) : '')
            + (protectedOn ? '&protected=1' : '');
    }

    /**
     * Whether a listed entry can be opened in place: an archive stored in a
     * plain tar, from the top level (one level down, no further).
     */
    function opensInPlace(listing, entry, nested = false) {
        return !nested && listing.format === 'tar' && entry.type === 'file' && previewKind(entry.name) === 'archive';
    }

    /**
     * What a gzipped file's preview adds to its meta line: its original
     * name, the size it unpacks to (the gzip trailer's, a hint), and damage.
     */
    function gzipNote(gzip) {
        if (!gzip) return '';
        const parts = ['gzip' + (gzip.name ? ' of ' + gzip.name : '')];
        if (Number.isInteger(gzip.unpacked)) parts.push('unpacks to ' + formatSize(gzip.unpacked));
        if (gzip.damaged) parts.push('damaged: showing what could be read');
        return parts.join(' · ');
    }

    // A local date as "2026-11-29 16:49", the width a listing's column keeps.
    function shortDate(ms) {
        const d = new Date(ms);
        const two = (n) => String(n).padStart(2, '0');
        return d.getFullYear() + '-' + two(d.getMonth() + 1) + '-' + two(d.getDate())
            + ' ' + two(d.getHours()) + ':' + two(d.getMinutes());
    }

    /**
     * An /archive answer as the preview shows it: `meta`, a summary line;
     * `rows`, one per entry ({ prefix: size and date, name: as shown, open:
     * the entry name to open in place, or null; see opensInPlace}); and
     * `text`, the rows as plain lines (a folder ends in '/', a link shows its
     * target). `nested` is a listing of an archive inside another. Set as
     * textContent, never as HTML.
     */
    function formatArchiveListing(data, { nested = false } = {}) {
        const total = data.total === 1 ? '1 entry' : data.total + ' entries';
        const meta = [data.format, total + (data.incomplete ? ' so far' : ''), formatSize(data.bytes) + ' unpacked'];
        if (data.truncated) meta.push('listing the first ' + data.entries.length);
        const rows = data.entries.map((e) => {
            const size = e.type === 'file' ? formatSize(e.size) : '';
            const date = typeof e.mtime === 'number' && e.mtime > 0 ? shortDate(e.mtime) : '';
            let name = e.name + (e.type === 'dir' ? '/' : '');
            if (e.type === 'link') name += ' → ' + e.target;
            return {
                prefix: size.padStart(10) + '  ' + date.padEnd(16) + '  ',
                name,
                open: opensInPlace(data, e, nested) ? e.name : null,
            };
        });
        const notes = [];
        if (data.incomplete) notes.push('', '(listing stopped early: the archive is too large to read through in time)');
        else if (data.unterminated) notes.push('', '(the archive ends without its end marker, so it may be cut short)');
        if (!data.entries.length && !data.incomplete) notes.push('(empty archive)');
        const text = rows.map((r) => r.prefix + r.name).concat(notes).join('\n');
        return { meta: meta.join(' · '), rows, notes, text };
    }

    /** Seconds as "1:05" or "1:02:05", for a media file's length. */
    function formatDuration(seconds) {
        if (!Number.isFinite(seconds) || seconds < 0) return '';
        const total = Math.round(seconds);
        const h = Math.floor(total / 3600);
        const m = Math.floor((total % 3600) / 60);
        const sec = String(total % 60).padStart(2, '0');
        return h ? h + ':' + String(m).padStart(2, '0') + ':' + sec : m + ':' + sec;
    }

    /**
     * URL of an upload, or of its check=1 preflight (`check`, with the file's
     * `size`, and no body). Relative, like downloadUrl. No `dest` means the
     * inbox. Every value is encoded: names come from the user's device.
     */
    function uploadUrl({ name, dest, onConflict, check = false, size } = {}) {
        let url = 'api/files/upload?name=' + encodeURIComponent(name);
        if (dest !== undefined && dest !== null) url += '&dest=' + encodeURIComponent(dest);
        if (onConflict) url += '&onConflict=' + encodeURIComponent(onConflict);
        if (check) url += '&check=1&size=' + encodeURIComponent(String(size));
        return url;
    }

    // The inbox, below the root. Its sweep is run.sh's (upload_retention_days),
    // and only for a folder the add-on made: one holding its .ctp-inbox marker.
    const INBOX = 'uploads';

    /**
     * What a folder row's "Upload here" looks like, from its listing entry:
     * null when it is not offered at all (a symlinked folder, which the
     * server refuses), else { disabled, hint, title }. The server makes the
     * same checks; this only keeps the UI from offering what it would refuse.
     */
    function uploadTarget(entry, rootPath) {
        if (!entry || entry.type !== 'dir' || entry.symlink) return null;
        if (entry.sensitive) {
            return {
                disabled: true,
                hint: 'Protected folders are never upload targets',
                title: 'This folder may hold secrets, so nothing is uploaded into it.',
            };
        }
        const rel = relativeTo(rootPath, entry.path);
        // The server's deps rule (files-upload.js, since the NFC names
        // fix): /^deps$/iu, folding case and U+017F (long s) to s. Matched
        // here so the sidebar never offers what the server refuses.
        if (/^deps$/iu.test(rel.split('/')[0])) {
            return {
                disabled: true,
                hint: 'Home Assistant manages this folder',
                title: 'deps holds the Python packages Home Assistant installs, so nothing is uploaded into it.',
            };
        }
        if (rel === INBOX) {
            return {
                disabled: false,
                hint: 'Cleared after upload_retention_days if the app made it',
                title: 'If the app made this folder (it holds .ctp-inbox), files here are deleted once they are older '
                    + 'than the upload_retention_days option (30 days unless changed). A folder you made is never cleared.',
            };
        }
        return { disabled: false, hint: '', title: 'Upload files into this folder' };
    }

    /**
     * Where files dropped or pasted on the sidebar go, from the listing
     * entry they were aimed at: the folder row a drop landed on, or the row
     * selected when a paste came. No entry, or a file's, is the inbox:
     * { dest: undefined }. A folder is Upload here, { dest: its path },
     * unless it is no upload target (uploadTarget): then { refused: why }.
     * `how` ('drop' or 'paste') words the advice for a symlinked folder.
     */
    function uploadDestination(entry, rootPath, how) {
        if (!entry || entry.type !== 'dir') return { dest: undefined };
        const target = uploadTarget(entry, rootPath);
        if (!target) {
            return {
                refused: entry.name + ' is a link to a folder. '
                    + (how === 'paste' ? 'Select the folder itself, then paste.' : 'Drop the files onto the folder itself.'),
            };
        }
        if (target.disabled) return { refused: target.title };
        return { dest: entry.path };
    }

    // Control characters, and the invisible marks that reorder or hide
    // text (bidirectional marks, embeddings, overrides and isolates, and
    // the byte-order mark): the same ranges files-upload.js strips from
    // upload names, so `photo<U+202E>gpj.exe` cannot read as `photoexe.jpg`
    // in the notice either.
    // eslint-disable-next-line no-control-regex
    const INVISIBLE = /[\x00-\x1f\x7f-\x9f\u200e\u200f\u202a-\u202e\u2066-\u2069\ufeff]/g;

    /** A file name from the user's device, as the sidebar shows it. */
    function displayName(name) {
        return String(name).replace(INVISIBLE, '');
    }

    /**
     * The sidebar's line for a failed upload request: the server's own
     * message when it sent one (it names the limit, the folder, the reason),
     * prefixed with the file's name unless it names the file already, else
     * one for the status. Status 0 is a request that never got an answer.
     */
    function uploadErrorText(status, data, name) {
        const shown = displayName(name);
        if (status === 0) return 'Could not reach the app to upload ' + shown + '. Check the connection and try again.';
        const said = data && typeof data.error === 'string' ? data.error : '';
        if (said) return said.includes(shown) ? said : shown + ': ' + said;
        if (status === 413) return shown + ' is over the upload limit (the app\'s upload_max_mb option).';
        return shown + ': upload failed (HTTP ' + status + ').';
    }

    /**
     * The notice's lines after a batch, and its kind ('', 'busy', 'error'):
     * what was uploaded (`results`, the server's answers), what the user
     * cancelled (`skipped`), the folders a drop left out (`folders`), every
     * refusal (`problems`, uploadErrorText lines), and what a 429 left
     * untried (`busy`: a route stops at its first one, so they get one
     * line together rather than a refusal each).
     */
    function uploadSummary({ results = [], skipped = [], folders = [], problems = [], busy = [] } = {}) {
        const lines = [];
        const last = results[results.length - 1];
        if (results.length > 1) {
            lines.push('Uploaded ' + results.length + ' files to ' + last.dir + '.');
        } else if (last) {
            lines.push((last.replaced ? 'Replaced ' : 'Uploaded ') + displayName(last.name)
                + (last.replaced ? ' in ' : ' to ') + last.dir + '.');
        }
        if (skipped.length) lines.push('Not uploaded: ' + skipped.map(displayName).join(', ') + '.');
        if (folders.length) {
            lines.push('Folders are not uploaded: ' + folders.map(displayName).join(', ')
                + '. Drop the files inside them instead.');
        }
        lines.push(...problems.map((p) => '⚠️ ' + p));
        if (busy.length) {
            lines.push('⏳ ' + (busy.length === 1 ? displayName(busy[0]) : String(busy.length))
                + ' not uploaded: too many uploads, try again in a minute.');
        }
        const kind = problems.length ? 'error' : busy.length ? 'busy' : '';
        return { lines, kind };
    }

    /**
     * The tab a key moves focus to in a horizontal tablist of `count` tabs,
     * focus being on tab `index`: Right and Left wrap around, Home and End go
     * to the ends. -1 for any other key, or when focus is not on a tab. Only
     * focus moves: Enter or Space (the tab's own click) switches.
     */
    function tabKeyTarget(key, index, count) {
        if (count < 1 || index < 0 || index >= count) return -1;
        switch (key) {
            case 'ArrowRight': return (index + 1) % count;
            case 'ArrowLeft': return (index - 1 + count) % count;
            case 'Home': return 0;
            case 'End': return count - 1;
            default: return -1;
        }
    }

    /**
     * The API base a view's file URLs start with: api/files for Files and
     * Recent changes, the session's own api/scratchpad/<id> for Scratchpad.
     * Relative, like downloadUrl. Uploads and the HA check are always
     * api/files.
     */
    function apiBase(view, sessionId) {
        return view === 'scratchpad' ? 'api/scratchpad/' + encodeURIComponent(sessionId) : 'api/files';
    }

    /** Tabs that show a folder tree (and so the Hidden/Protected toggles). */
    function browsesTree(tab) {
        return tab === 'files' || tab === 'scratchpad';
    }

    /** Whether the sidebar's upload controls apply on a tab: not on Scratchpad, which is read-only. */
    function uploadsAllowed(tab) {
        return tab !== 'scratchpad';
    }

    /** Whether api/scratchpad/sessions answered with one (see isListing). */
    function isSessions(data) {
        return !!data && typeof data === 'object' && !Array.isArray(data) && Array.isArray(data.sessions);
    }

    /**
     * Which session the Scratchpad tab shows: the user's pick while it is
     * still listed, else the active one. `fellBack` says a pick was dropped,
     * so the UI can say why the view changed.
     */
    function shownSession(answer, picked) {
        const listed = picked && answer.sessions.some((s) => s.id === picked);
        if (listed) return { id: picked, fellBack: false };
        return { id: answer.active || null, fellBack: Boolean(picked) };
    }

    /** A picker option's text: name · cwd · busy|idle|running|ended, "(active)" on the active one. */
    function sessionLabel(s, isActive) {
        const state = s.live ? (s.status || 'running') : 'ended';
        const parts = [s.label];
        if (s.cwd && s.cwd !== s.label) parts.push(s.cwd);
        parts.push(state);
        return parts.join(' \u00b7 ') + (isActive ? ' (active)' : '');
    }

    /**
     * Whether a listing's answer (api/files/list or api/files/recent) is
     * one: an object with an entries array. getJson reads a 200 that is not
     * JSON (a proxy's page, say) as {}, which is not.
     */
    function isListing(data) {
        return !!data && typeof data === 'object' && Array.isArray(data.entries);
    }

    /**
     * What a view says about the names the server could not read (not
     * valid UTF-8) and so left out: its `unreadableNames` count. '' when
     * there are none, or no count (an older server). `kind`: 'zip' (a
     * sentence for the zip's notice), 'folder' (a note under a folder), or
     * 'recent' (a note under Recent changes, whose count covers every name
     * the walk passed, of whatever age, so it claims nothing about when
     * they changed).
     */
    function unreadableNote(n, kind) {
        if (!Number.isInteger(n) || n <= 0) return '';
        const names = n + (n === 1 ? ' name' : ' names');
        const verb = n === 1 ? 'is' : 'are';
        if (kind === 'zip') return names + ' could not be read (not valid UTF-8) and ' + verb + ' left out.';
        if (kind === 'folder') return names + ' here could not be read (not valid UTF-8) and ' + verb + ' not shown';
        return names + ' could not be read (not valid UTF-8)';
    }

    const api = {
        shellQuote, formatSize, formatAgo, clampWidth, relativeTo, downloadUrl, isImagePath, viewUrl,
        previewKind, archiveUrl, formatArchiveListing, formatDuration, opensInPlace, gzipNote,
        uploadUrl, uploadTarget, uploadDestination, uploadErrorText, displayName, uploadSummary, tabKeyTarget,
        isListing, unreadableNote,
        apiBase, browsesTree, uploadsAllowed, isSessions, shownSession, sessionLabel,
        INBOX, DEFAULT_WIDTH, IMAGE_EXTENSIONS, AUDIO_EXTENSIONS, VIDEO_EXTENSIONS, ZIP_EXTENSIONS, MAX_VIEW_BYTES,
    };
    if (typeof module !== 'undefined' && module.exports) module.exports = api;
    root.FilesSidebar = api;
})(typeof self !== 'undefined' ? self : this);
