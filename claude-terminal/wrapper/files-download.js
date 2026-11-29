'use strict';

/**
 * Downloads for the Files sidebar: one file as an attachment, or a folder as
 * a zip streamed with yazl. Also the preview's reads: /view, one image,
 * audio or video file inline (a download in all but its headers, with byte
 * ranges), and /archive, what a zip or tar holds (files-archive.js).
 *
 * A module of its own rather than more of files-api.js, which is the
 * read-only browser (list, preview, recent changes, the config check) and
 * stays free of streaming and archive code. Everything that decides WHAT may
 * be shown stays there and is called from here - resolve() and its realpath
 * confinement, and walkEntryType(), the one visibility rule the listing, the
 * recent-changes walk and the zip walk share - so they cannot drift apart.
 *
 * No listener and no side effects at require time, so tests import it
 * directly (same reason as http-guards.js).
 */

const fsp = require('node:fs/promises');
const path = require('node:path');
const { pipeline, Readable, Transform } = require('node:stream');
const express = require('express');
const yazl = require('yazl');
const {
    walkEntryType,
    textDirent,
    BYTE_NAMES,
    allowsProtected,
    sendError,
    FilesError,
    MAX_RECENT_DEPTH,
    MAX_RECENT_VISITS,
    RECENT_TIME_BUDGET_MS,
} = require('./files-api');
const { createCrossSiteGuard } = require('./http-guards');
const { archiveFormat, listArchive, listNestedArchive } = require('./files-archive');

// Uncompressed bytes one zip may hold. Fixed, not an option: it bounds how
// long one download keeps a Raspberry Pi's CPU and disk busy. The recorder
// database alone is often bigger, so zipping all of /config is usually
// refused, and the refusal names the biggest files so the user can see why.
const MAX_ZIP_BYTES = 200 * 1024 * 1024;
// Zips running at once, from the request until the transfer settles.
const MAX_CONCURRENT_ZIPS = 2;

/**
 * The zip budget: at most `max` zips at once. One instance can be shared by
 * several download routers (server.js hands the same one to the Files
 * router and to every Scratchpad session's), so the cap stays global: one
 * per router would multiply it, and it is there to keep a Raspberry Pi's CPU
 * for the terminal. release() never goes below zero, but callers must still
 * release exactly once per take: with a shared budget, a double release
 * would let another router's zip run past the cap.
 */
function createZipSlots(max = MAX_CONCURRENT_ZIPS) {
    let inFlight = 0;
    return Object.freeze({
        max,
        tryTake() {
            if (inFlight >= max) return false;
            inFlight++;
            return true;
        },
        release() {
            if (inFlight > 0) inFlight--;
        },
    });
}
// How many of the largest files a refusal names.
const LARGEST_NAMED = 5;

// Formats that are compressed already: deflating them again costs a
// Raspberry Pi's CPU and saves next to nothing, so they are stored. Images,
// audio, video, archives and compressed streams, and the zip-based office
// and Java/Android packages.
const STORED = new RegExp('\\.(' + [
    'jpe?g', 'png', 'webp', 'gif', 'heic', 'avif',
    'mp3', 'm4a', 'aac', 'ogg', 'opus', 'flac',
    'mp4', 'mkv', 'webm', 'mov',
    'gz', 'tgz', 'zip', '7z', 'xz', 'bz2', 'zst', 'rar', 'br', 'lz4',
    'docx', 'xlsx', 'pptx', 'jar', 'apk',
].join('|') + ')$', 'i');

// Zip names use '/' only, and yazl reads a backslash as one; a Linux name
// holding one keeps a '_' instead.
const zipSafe = (name) => name.replace(/\\/g, '_');

// An entry's mtime as yazl can write it. yazl 3.3.1 puts the whole seconds in
// the Info-ZIP extended timestamp with writeUInt32LE, which throws on a
// negative number - and it does so in a stream 'end' listener, out of
// zip.on('error')'s reach, so one file dated before 1970 would take the
// wrapper and every terminal session down. Such a file goes in at the epoch
// (its DOS date says 1980, the least it can say, either way). Anything below
// 0 ms counts: Math.floor makes half a second before the epoch -1. Past 2038
// is yazl's own business: it clamps that end itself.
const EPOCH = new Date(0);
const zipMtime = (mtime) => (mtime.getTime() >= 0 ? mtime : EPOCH);

// Same steps as the sidebar's formatSize (public/files-sidebar.js), for
// messages the UI shows as they are.
function formatSize(bytes) {
    if (bytes < 1024) return `${bytes} B`;
    if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
    return `${(bytes / 1024 / 1024).toFixed(1)} MB`;
}

/**
 * Passes exactly `size` bytes and fails if the source ends short of them:
 * the file shrank after it was measured. The response then aborts instead
 * of ending cleanly at a length that would pass for the whole file.
 */
function exactSize(size) {
    let seen = 0;
    return new Transform({
        transform(chunk, encoding, callback) {
            seen += chunk.length;
            callback(null, chunk);
        },
        flush(callback) {
            callback(seen === size ? null : new Error(`file changed while it was read (${seen} of ${size} bytes)`));
        },
    });
}

// A client that stops reading must not hold a descriptor forever: the server
// has no socket timeout of its own.
const IDLE_MS = 60 * 1000;

// Headers a failed download may already have set. An error answer is JSON and
// must never be saved as an attachment.
function dropAttachmentHeaders(res) {
    for (const header of ['Content-Disposition', 'Content-Type', 'Content-Length', 'X-Content-Type-Options',
        'Content-Security-Policy', 'Cross-Origin-Resource-Policy', 'Accept-Ranges', 'Content-Range']) {
        res.removeHeader(header);
    }
}

/**
 * Pipe a source stream into a response, totally: it never throws, and
 * `release` (closing whatever the source reads from) runs on every path -
 * the response already gone, a setup that fails, a transfer that ends or
 * aborts, a client that stalls for idleMs. `release` must be idempotent.
 * Shared by single-file and zip downloads, so they cannot differ in cleanup.
 *
 * makeSource() builds the source; `through` are Transforms between it and the
 * response. A client that simply left (ERR_STREAM_PREMATURE_CLOSE) is not
 * logged, one cut off for stalling is logged once as such, and any other
 * failure as an abort, with `label` JSON-quoted so a name cannot forge a
 * line. `logStall` false leaves the stall unlogged too.
 */
function streamBody(res, { makeSource, through = [], release, label = 'download', log = console.error, idleMs = IDLE_MS, logStall = true }) {
    let source = null;
    let stalled = false;
    try {
        if (res.destroyed || res.writableEnded) {
            release();
            return;
        }
        res.setTimeout(idleMs, () => {
            stalled = true;
            res.destroy(new Error('client stalled'));
        });
        source = makeSource();
        pipeline(source, ...through, res, (err) => {
            release();
            if (stalled) {
                // A paused <video> stops reading, and resumes with a new
                // Range request: for /view a stall is routine, not news.
                if (!logStall) return;
                // One quiet line, so a proxy that stops reading (ingress)
                // can be told apart from a user who cancelled.
                log(`Download of ${JSON.stringify(label)} cut off: client stalled for ${idleMs} ms`);
            } else if (err && err.code !== 'ERR_STREAM_PREMATURE_CLOSE') {
                log(`Download of ${JSON.stringify(label)} aborted: ${err.message}`);
            }
        });
    } catch (err) {
        if (source) source.destroy();
        release();
        dropAttachmentHeaders(res);
        sendError(res, err, log);
    }
}

/**
 * The one byte range a Range header asks for, against a file of `size`
 * bytes: { start, end } (inclusive), 'unsatisfiable', or null to send the
 * whole file. Only a single "bytes=" range is honoured; several ranges, or
 * anything malformed, is answered with the whole file, which RFC 9110 allows
 * a server to do. Media elements ask for one range at a time.
 */
function parseRange(header, size) {
    if (typeof header !== 'string') return null;
    const match = /^bytes=(\d*)-(\d*)$/.exec(header.trim());
    if (!match || (match[1] === '' && match[2] === '')) return null;
    if (match[1] === '') {
        const suffix = Number(match[2]);
        if (suffix === 0 || size === 0) return 'unsatisfiable';
        return { start: Math.max(size - suffix, 0), end: size - 1 };
    }
    const start = Number(match[1]);
    if (start >= size) return 'unsatisfiable';
    const end = match[2] === '' ? size - 1 : Math.min(Number(match[2]), size - 1);
    if (end < start) return null;
    return { start, end };
}

/**
 * Send an opened file ({ handle, stat }) on streamBody, with the headers
 * `setHeaders(res)` sets. Shared by the attachment and the inline view, so
 * they cannot differ in cleanup or in how a file that changes is handled.
 *
 * `ranges` honours a Range header (parseRange) with a 206, or a 416 for one
 * past the end; media elements need it to seek, and Safari will not play
 * audio or video without it. An If-Range cannot be checked (nothing is sent
 * to validate it against), so a request carrying one gets the whole file.
 */
function sendOpened({ handle, stat, name }, req, res, setHeaders, {
    log = console.error, idleMs = IDLE_MS, ranges = false, logStall = true,
} = {}) {
    const release = () => { handle.close().catch(() => {}); };
    let start = 0;
    let end = stat.size - 1;
    try {
        if (res.destroyed || res.writableEnded) {
            release();
            return;
        }
        const range = ranges && !req.get('if-range') ? parseRange(req.get('range'), stat.size) : null;
        if (range === 'unsatisfiable') {
            release();
            res.status(416).set('Content-Range', `bytes */${stat.size}`).json({ error: 'Range not satisfiable' });
            return;
        }
        setHeaders(res);
        if (ranges) res.set('Accept-Ranges', 'bytes');
        if (range) {
            ({ start, end } = range);
            res.status(206).set('Content-Range', `bytes ${start}-${end}/${stat.size}`);
        } else {
            res.status(200);
        }
        res.set('Content-Length', String(end - start + 1));
    } catch (err) {
        release();
        dropAttachmentHeaders(res);
        sendError(res, err, log);
        return;
    }
    if (stat.size === 0 || req.method === 'HEAD') {
        release();
        res.end();
        return;
    }
    // Exactly the bytes Content-Length announced: a file that grows meanwhile
    // is cut at it (end), one that shrinks fails (exactSize).
    streamBody(res, {
        makeSource: () => handle.createReadStream({ start, end }),
        through: [exactSize(end - start + 1)],
        release,
        label: name,
        log,
        idleMs,
        logStall,
    });
}

/**
 * Send an opened file ({ handle, stat, name }) as an attachment. The
 * filename goes through Express's res.attachment(), which encodes it per
 * RFC 6266 (ASCII fallback plus filename* in UTF-8).
 */
function sendAttachment(opened, req, res, options = {}) {
    sendOpened(opened, req, res, (r) => {
        r.attachment(opened.name);
        r.set({
            'Content-Type': 'application/octet-stream',
            'X-Content-Type-Options': 'nosniff',
        });
    }, options);
}

// Image formats the preview shows, by extension: the ones every browser the
// app supports decodes in an <img>. HEIC and TIFF are left out (Safari only),
// and so download as before. Mirrored by IMAGE_EXTENSIONS in
// public/files-sidebar.js, which test/files-view.test.js holds in step.
const IMAGE_TYPES = Object.freeze({
    png: 'image/png',
    jpg: 'image/jpeg',
    jpeg: 'image/jpeg',
    gif: 'image/gif',
    webp: 'image/webp',
    avif: 'image/avif',
    bmp: 'image/bmp',
    ico: 'image/x-icon',
    svg: 'image/svg+xml',
});
// Audio and video the preview plays in <audio> / <video>. Whether a given
// file plays is the browser's call (codecs inside the container); one it
// cannot play falls back to a message. Mirrored by AUDIO_EXTENSIONS and
// VIDEO_EXTENSIONS in public/files-sidebar.js.
const AUDIO_TYPES = Object.freeze({
    mp3: 'audio/mpeg',
    m4a: 'audio/mp4',
    aac: 'audio/aac',
    ogg: 'audio/ogg',
    oga: 'audio/ogg',
    opus: 'audio/ogg',
    wav: 'audio/wav',
    flac: 'audio/flac',
});
const VIDEO_TYPES = Object.freeze({
    mp4: 'video/mp4',
    m4v: 'video/mp4',
    webm: 'video/webm',
    mov: 'video/quicktime',
});
const VIEW_TYPES = Object.freeze({ ...IMAGE_TYPES, ...AUDIO_TYPES, ...VIDEO_TYPES });
// Bytes of one image the preview loads. Bigger ones are offered as a
// download only: decoding a 100 MB panorama would cost a phone more than a
// look is worth. Audio and video have no cap: they stream, a range at a
// time. Mirrored in files-sidebar.js.
const MAX_VIEW_BYTES = 25 * 1024 * 1024;

const extensionOf = (name) => {
    const match = /\.([a-z0-9]+)$/i.exec(String(name));
    return match ? match[1].toLowerCase() : null;
};
/** The image type a name's extension says, or null. */
const imageType = (name) => IMAGE_TYPES[extensionOf(name)] || null;
/** The type /view serves a name as (image, audio or video), or null. */
const viewType = (name) => VIEW_TYPES[extensionOf(name)] || null;

/**
 * Send an opened image, audio or video file inline, for the preview. Its
 * type comes from the name, never from sniffing (nosniff), so a file named
 * .png is decoded as a PNG or not at all. Ranges are honoured (sendOpened),
 * and a stalled transfer, which is what a paused video is, goes unlogged.
 * The CSP's sandbox and default-src 'none' matter for SVG: shown in an <img>
 * it runs no script anyway, but the same URL opened on its own (a new tab)
 * would otherwise be a same-origin document whose script could drive the
 * terminal. Under the sandbox it has an opaque origin, and no script runs.
 */
function sendInline(opened, req, res, options = {}) {
    sendOpened(opened, req, res, (r) => {
        r.set({
            'Content-Type': opened.type,
            'Content-Disposition': 'inline',
            'X-Content-Type-Options': 'nosniff',
            'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; sandbox",
            'Cross-Origin-Resource-Policy': 'same-origin',
        });
    }, { ...options, ranges: true, logStall: false });
}

/**
 * Send a planned zip ({ name, files }) on streamBody, its entries opened
 * through `openFile` (files-api's: O_NOFOLLOW, the tiers, the /proc
 * re-check), never by yazl's addFile, which opens by path and follows
 * symlinks. Lazily: yazl asks for an entry's stream only when it reaches it,
 * so one file is open at a time however many the zip holds.
 *
 * Every failure after the first byte aborts the response, so the browser
 * shows a failed download rather than a cut-off archive that looks whole;
 * streamBody logs it (a client that simply left excepted). Three sources of
 * failure, none of which may throw:
 * - yazl reports a refused open and a file that shrank since planning as an
 *   'error' on the ZipFile, a plain EventEmitter, NOT on outputStream;
 * - yazl pipes an entry's stream without listening for its errors (a read
 *   error);
 * - the client leaving or stalling, which streamBody turns into `release`.
 * The first two are forwarded into outputStream, which fails the pipeline.
 * Unheard, either would be an uncaught exception and restart the wrapper
 * and every terminal session with it. Keep both listeners, and the final
 * catch on the opener's promise.
 *
 * `release` cannot stop yazl by destroying outputStream: yazl would still
 * ask for the next entry. So it sets `aborted`, which the opener checks
 * before and after each open, and destroys the entry being read, which
 * closes its handle.
 */
function sendZipBody(plan, req, res, { openFile, log = console.error, idleMs = IDLE_MS, onSettled = () => {} }) {
    try {
        if (res.destroyed || res.writableEnded) {
            onSettled();
            return;
        }
        res.status(200);
        res.attachment(plan.name);   // also Content-Type: application/zip
        res.set('X-Content-Type-Options', 'nosniff');
    } catch (err) {
        onSettled();
        dropAttachmentHeaders(res);
        sendError(res, err, log);
        return;
    }
    // A zip's length is not known before it is built; a HEAD would build it
    // only to throw it away.
    if (req.method === 'HEAD') {
        onSettled();
        res.end();
        return;
    }

    let aborted = false;
    let reading = null;   // the entry stream being read, if any
    // streamBody runs this once the transfer has settled, on every path.
    const release = () => {
        aborted = true;
        if (reading) reading.destroy();
        onSettled();
    };

    // Resolves to the entry's stream, or null once the download is gone (the
    // handle closed). A grown file is cut at its planned size, so a live log
    // can still be zipped and the zip stays under the cap; a shrunk one
    // fails yazl's size check, and so the download. An empty file is opened
    // too, so one that has gone since planning still fails the zip.
    async function openEntry(file, fail) {
        const { handle } = await openFile(file.full);
        if (aborted || file.size === 0) {
            await handle.close().catch(() => {});
            return aborted ? null : Readable.from([], { objectMode: false });
        }
        let stream;
        try {
            stream = handle.createReadStream({ start: 0, end: file.size - 1 });
        } catch (err) {
            await handle.close().catch(() => {});
            throw err;
        }
        stream.on('error', fail);
        reading = stream;
        stream.once('close', () => {
            if (reading === stream) reading = null;
        });
        return stream;
    }

    streamBody(res, {
        makeSource: () => {
            const zip = new yazl.ZipFile();
            // The entry being added, named in the log: "the zip failed" alone
            // does not say which file changed or could not be read. Entries
            // go one at a time, and yazl stops at the first error, so the
            // last one asked for is the one that failed. JSON-quoted, so a
            // name cannot forge a log line.
            let current = null;
            const fail = (err) => {
                const message = (err && err.message) || String(err);
                zip.outputStream.destroy(new Error(current === null ? message : `${JSON.stringify(current)}: ${message}`));
            };
            zip.on('error', fail);
            for (const file of plan.files) {
                const options = { mtime: zipMtime(file.mtime), mode: file.mode, size: file.size, compress: !STORED.test(file.name) };
                zip.addReadStreamLazy(file.name, options, (callback) => {
                    // Only saves an open: the check after the open, which
                    // the tests cover, is what keeps a gone client's
                    // descriptor from leaking.
                    if (aborted) return;
                    current = file.name;
                    openEntry(file, fail)
                        .then((stream) => {
                            if (stream) callback(null, stream);
                        }, (err) => {
                            if (!aborted) callback(err);   // yazl emits it as 'error'
                        })
                        .catch(fail);
                });
            }
            zip.end();
            return zip.outputStream;
        },
        release,
        label: plan.name,
        log,
        idleMs,
    });
}

/**
 * Downloads over a files-api instance, whose `root` (as configured) names a
 * zip of the root itself. The walk bounds default to the recent-changes
 * walk's, and are injectable for tests, as is `onListed`, which runs between
 * a folder being listed and being opened.
 */
function createDownloads({
    api,
    onListed = null,
    maxZipBytes = MAX_ZIP_BYTES,
    maxDepth = MAX_RECENT_DEPTH,
    maxVisits = MAX_RECENT_VISITS,
    timeBudgetMs = RECENT_TIME_BUDGET_MS,
    // Test seam: runs once the file is open or the zip is planned, before
    // the first byte goes out, so a test can change the disk at exactly the
    // moment that matters (the same idea as files-api's onResolved).
    beforeStream = null,
    idleMs = IDLE_MS,
} = {}) {
    // The name the user asked for: the requested path's last component once
    // normalised, so 'a.txt/.', 'a.txt/' and 'x/../a.txt' all name a.txt. A
    // symlink's own name, not its target's. Only called after resolve() has
    // accepted the path, so it is a string inside the root. Empty only for
    // the filesystem root, which the callers fall back from.
    const requestedName = (requested) => path.basename(path.resolve(api.root, requested));

    /**
     * Resolve and open one file for download: { handle, stat, name }.
     * files-api's openRequested() makes the checks (kind by requested name
     * and realpath, the O_NOFOLLOW open, the /proc re-check). The name is
     * the one the user asked for, not a symlink target's. The caller owns
     * the handle.
     */
    async function openForDownload(requested, { allowSensitive = false } = {}) {
        const { handle, stat, real } = await api.openRequested(requested, { allowSensitive, action: 'download' });
        try {
            if (beforeStream) await beforeStream(real);
        } catch (err) {
            await handle.close().catch(() => {});
            throw err;
        }
        return { handle, stat, name: requestedName(requested) || path.basename(real) };
    }

    /**
     * Walk a folder and decide what its zip holds, before a byte is sent:
     * { name, files: [{ full, name, size, mtime, mode }], bytes, unreadableNames }.
     *
     * Left out, whatever protected=1 says: never-shown and sensitive entries
     * (a sensitive folder is not even entered), symlinks (never followed and
     * never archived), anything but regular files and folders, and partial
     * files (PARTIAL_FILE, which covers in-flight uploads). Names that are not
     * valid UTF-8 are left out too (a zip entry and a request both name a
     * file by string), with all that is in such a folder, and counted in
     * `unreadableNames`, so the preflight can say so. Refused with 413:
     * a walk that hits a bound, and a total over the cap.
     */
    async function planZip(requested) {
        const { real, relative, kind, root: rootReal } = await api.resolve(requested);
        if (kind === 'sensitive') throw new FilesError(403, 'This folder may hold secrets and is never zipped');
        let stat;
        try {
            stat = await fsp.stat(real);
        } catch {
            throw new FilesError(404, 'Not found or not allowed');
        }
        if (!stat.isDirectory()) throw new FilesError(400, 'Not a folder');

        // The archive's top folder, and the zip's name. For the root, its
        // name as configured (config), not its realpath (/homeassistant on a
        // real install). Otherwise the name that was asked for, as for a
        // single download: a symlinked folder zips under the link's name,
        // not its target's.
        // Every entry name starts with it, so it alone can trip the checks
        // yazl makes on a whole name (validateMetadataPath): a leading drive
        // letter ("C:backup") is refused as absolute, and would fail the
        // download after its preflight had passed. A leading '/', a '..'
        // component and an empty name cannot come out of the walk.
        const top = zipSafe(relative === ''
            ? path.basename(path.resolve(api.root))
            : requestedName(requested) || path.basename(real))
            .replace(/^([a-zA-Z]):/, '$1_');
        const files = [];
        let bytes = 0;
        let visits = 0;
        let unreadableNames = 0;
        let cut = null;   // why the walk stopped early, for the refusal
        const deadline = Date.now() + timeBudgetMs;

        async function walk(dir, depth) {
            if (depth > maxDepth) {
                cut = `it is nested more than ${maxDepth} folders deep`;
                return;
            }
            if (onListed) await onListed(dir);
            let handle;
            try {
                handle = await fsp.opendir(dir, BYTE_NAMES);
            } catch (err) {
                if (depth === 0) throw new FilesError(400, `Cannot read folder (${err.code || 'error'})`);
                return;   // vanished or unreadable since its parent was listed
            }
            // Every dir is built from realpaths plus real folder names, so if
            // it is not its own realpath it was swapped for a link since the
            // listing. Skip it: its names and sizes must not reach the plan.
            try {
                if (await fsp.realpath(dir) !== dir) throw new Error('swapped');
            } catch {
                await handle.close().catch(() => {});
                return;
            }
            // Listed first and sorted by name, so the archive's order does
            // not depend on the filesystem's listing order: the same folder
            // zips to the same entries in the same order.
            const dirents = [];
            try {
                for await (const dirent of handle) {
                    if (++visits > maxVisits) {
                        cut = `it holds more than ${maxVisits} entries`;
                        break;
                    }
                    if (Date.now() > deadline) {
                        cut = 'listing it took too long';
                        break;
                    }
                    if (textDirent(dirent)) dirents.push(dirent);
                    else unreadableNames++;
                }
            } catch {
                // Folder changed under us; keep what was read.
            } finally {
                // Breaking out of for-await closes the handle already.
                await handle.close().catch(() => {});
            }
            dirents.sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
            const subdirs = [];
            for (const dirent of dirents) {
                if (Date.now() > deadline) {
                    cut = cut || 'listing it took too long';
                    break;
                }
                const full = path.join(dir, dirent.name);
                const type = walkEntryType(path.relative(rootReal, full), dirent);
                if (type === 'dir') {
                    subdirs.push(full);
                    continue;
                }
                if (type !== 'file') continue;
                let st;
                try {
                    st = await fsp.lstat(full);
                } catch {
                    continue;
                }
                if (!st.isFile()) continue;   // swapped since the listing
                const name = `${top}/${zipSafe(path.relative(real, full))}`;
                files.push({ full, name, size: st.size, mtime: st.mtime, mode: st.mode });
                bytes += st.size;
            }
            for (const sub of subdirs) {
                if (cut) return;
                await walk(sub, depth + 1);
            }
        }

        // The biggest files seen, named in every 413 so the user can see why.
        const largest = (label) => {
            const top5 = [...files]
                .sort((a, b) => b.size - a.size)
                .slice(0, LARGEST_NAMED)
                .map((f) => `${f.name.slice(top.length + 1)} (${formatSize(f.size)})`);
            return top5.length ? ` ${label}: ${top5.join(', ')}` : '';
        };

        await walk(real, 0);
        if (cut) {
            throw new FilesError(413,
                `This folder is too big to zip: ${cut}. Zip a folder inside it instead.${largest('Largest so far')}`);
        }
        if (bytes > maxZipBytes) {
            throw new FilesError(413,
                `This folder holds ${formatSize(bytes)}, over the ${formatSize(maxZipBytes)} zip limit.${largest('Largest')}`);
        }
        return { name: `${top}.zip`, files, bytes, unreadableNames };
    }

    /**
     * Stream a planned zip. Never throws: a failure before the first byte is
     * a JSON error, one after it an aborted response. `onSettled` runs once
     * the zip is over, however it ended (it may run more than once; the
     * caller makes it idempotent).
     */
    async function sendZip(plan, req, res, { log = console.error, onSettled = () => {} } = {}) {
        try {
            if (beforeStream) await beforeStream(plan);
        } catch (err) {
            onSettled();
            sendError(res, err, log);
            return;
        }
        sendZipBody(plan, req, res, { openFile: api.openFile, log, idleMs, onSettled });
    }

    return {
        openForDownload,
        sendFile: (opened, req, res, log) => sendAttachment(opened, req, res, { log, idleMs }),
        sendInline: (opened, req, res, log) => sendInline(opened, req, res, { log, idleMs }),
        planZip,
        sendZip,
    };
}

/**
 * Express router for the downloads. Mounted by server.js at /api/files,
 * beside createFilesRouter, before the terminal proxy and static files.
 *
 * GET, read-only, no CORS headers: another site cannot read the answer, and
 * a request the browser marks cross-site (Sec-Fetch-Site) is refused before
 * anything else, so another site cannot start one either (http-guards.js,
 * createCrossSiteGuard). Every failure before the first byte is a JSON
 * error; after it, the response is aborted and logged. /view is the same
 * single-file read under the same guards, answered inline; /archive opens
 * the file the same way and answers with its listing.
 *
 * At most `zipSlots.max` zips run at once (across every router sharing
 * `zipSlots`), counted from the request until the
 * transfer settles: each walks a tree and deflates up to 200 MB, and on a
 * Raspberry Pi a few at once would starve the terminal. The rate limiter
 * bounds how often they start; this bounds how many run together.
 *
 * A check=1 preflight holds a slot only while it plans, and frees it when it
 * answers. So the download that follows a passed preflight can still get the
 * 429 if two other zips start in between. That is accepted: it is one more
 * way a download can fail after its preflight passed (a file deleted, the
 * folder grown past the cap), and ends the same way: a failed download.
 */
function createDownloadRouter({
    downloads, fileLimiter, zipLimiter,
    maxZips = MAX_CONCURRENT_ZIPS,
    // Passed in to share one budget across routers; its own max wins over
    // maxZips then. The default keeps a router on its own budget, as before.
    zipSlots = createZipSlots(maxZips),
    // Test seam: listArchive's bounds (maxEntries, timeBudgetMs, ...).
    archiveLimits = {},
    log = console.error,
}) {
    const router = express.Router();
    // Before the limiters, so a refused request costs no one's budget.
    const sameSite = createCrossSiteGuard({ log });

    router.get('/download', sameSite, fileLimiter, async (req, res) => {
        res.set('Cache-Control', 'no-store');
        let opened;
        try {
            opened = await downloads.openForDownload(req.query.path, { allowSensitive: allowsProtected(req) });
        } catch (err) {
            return sendError(res, err, log);
        }
        downloads.sendFile(opened, req, res, log);
    });

    // An image, audio or video file, inline, for the preview (sendInline).
    // Its type is checked by the requested name before anything is opened,
    // and an image's size once it is: neither refusal holds a descriptor.
    router.get('/view', sameSite, fileLimiter, async (req, res) => {
        res.set('Cache-Control', 'no-store');
        const type = viewType(req.query.path);
        let opened;
        try {
            if (typeof req.query.path !== 'string' || !type) {
                throw new FilesError(415, 'Not a file the preview can show');
            }
            opened = await downloads.openForDownload(req.query.path, { allowSensitive: allowsProtected(req) });
        } catch (err) {
            return sendError(res, err, log);
        }
        if (imageType(req.query.path) && opened.stat.size > MAX_VIEW_BYTES) {
            await opened.handle.close().catch(() => {});
            return sendError(res, new FilesError(413,
                `Too large to preview (${formatSize(opened.stat.size)}, the limit is ${formatSize(MAX_VIEW_BYTES)}). Download it instead.`), log);
        }
        downloads.sendInline({ ...opened, type }, req, res, log);
    });

    // What a zip or tar holds, as JSON (files-archive.js). With entry=, what
    // the archive stored under that name in a plain tar holds instead (a
    // backup's per-app .tar.gz). Takes a zip slot: inflating a big .tar.gz
    // to find its headers costs a Pi's CPU like building a zip does, and
    // shares that budget.
    router.get('/archive', sameSite, fileLimiter, async (req, res) => {
        res.set('Cache-Control', 'no-store');
        const format = typeof req.query.path === 'string' ? archiveFormat(req.query.path) : null;
        if (!format) return sendError(res, new FilesError(415, 'Not an archive the preview can list'), log);
        const { entry } = req.query;
        if (entry !== undefined && (typeof entry !== 'string' || entry === '' || entry.length > 4096)) {
            return sendError(res, new FilesError(400, 'Invalid entry'), log);
        }
        if (!zipSlots.tryTake()) {
            return res.status(429).json({
                error: `${zipSlots.max} archives are already being read or zipped. Try again when one has finished.`,
            });
        }
        let gone = false;
        res.on('close', () => { gone = true; });
        let opened = null;
        let listing = null;
        let failure = null;
        try {
            opened = await downloads.openForDownload(req.query.path, { allowSensitive: allowsProtected(req) });
            const options = { isAborted: () => gone, ...archiveLimits };
            listing = entry === undefined
                ? await listArchive(opened.handle, opened.stat.size, format, options)
                : await listNestedArchive(opened.handle, opened.stat.size, entry, options);
        } catch (err) {
            failure = err;
        } finally {
            if (opened) await opened.handle.close().catch(() => {});
            zipSlots.release();
        }
        // Answered only once the file is closed and the slot is back, so a
        // request the browser makes right after this answer finds it free.
        if (gone) return;
        if (failure) sendError(res, failure, log);
        else res.json(listing);
    });

    // protected=1 is not read here: zips never hold protected files.
    router.get('/download-zip', sameSite, zipLimiter, async (req, res) => {
        res.set('Cache-Control', 'no-store');
        if (!zipSlots.tryTake()) {
            return res.status(429).json({
                error: `${zipSlots.max} zips are already being prepared or sent. Try again when one has finished.`,
            });
        }
        let settled = false;
        // The only place a slot is released, and only once: sendZip's
        // onSettled may run more than once, and the budget may be shared.
        const settle = () => {
            if (settled) return;
            settled = true;
            zipSlots.release();
        };
        let plan;
        try {
            plan = await downloads.planZip(req.query.path);
        } catch (err) {
            settle();
            return sendError(res, err, log);
        }
        // check=1 is the UI's preflight: the same plan, answered as JSON, so
        // a refusal reaches the sidebar as a message before the browser is
        // handed a download that could only fail silently.
        if (req.query.check === '1') {
            settle();   // the download that follows queues anew (see above)
            return res.json({ name: plan.name, files: plan.files.length, bytes: plan.bytes, unreadableNames: plan.unreadableNames });
        }
        try {
            await downloads.sendZip(plan, req, res, { log, onSettled: settle });
        } catch (err) {
            settle();
            sendError(res, err, log);   // destroys the response if it had begun
        }
    });

    return router;
}

module.exports = {
    createDownloads,
    createDownloadRouter,
    createZipSlots,
    sendAttachment,
    sendInline,
    parseRange,
    imageType,
    viewType,
    streamBody,
    IMAGE_TYPES,
    AUDIO_TYPES,
    VIDEO_TYPES,
    MAX_VIEW_BYTES,
    MAX_ZIP_BYTES,
    MAX_CONCURRENT_ZIPS,
};
