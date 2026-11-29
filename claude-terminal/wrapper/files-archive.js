'use strict';

/**
 * Archive listings for the Files preview: the names, sizes and dates inside a
 * zip (and the formats that are zips under another name), or a tar, plain or
 * compressed with gzip, Zstandard or Brotli. Never their contents: nothing is
 * extracted, and no name in an archive is ever used as a path.
 *
 * One level down as well: an archive stored in a plain tar (a Home Assistant
 * backup is a tar of one .tar.gz per app) is listed in place, through a
 * window onto the outer file (sliceHandle). Only a plain tar: its entries lie
 * at offsets a header walk can find, where a compressed one would have to be
 * inflated up to the entry, and a zip's entries are themselves compressed.
 *
 * Reads an already opened FileHandle (files-api's openRequested: O_NOFOLLOW,
 * the tiers, the /proc re-check) and never closes it; the caller owns it.
 *
 * - zip: yauzl reads the central directory only, through a reader on that
 *   handle (HandleReader), so it never opens a path of its own. decodeStrings
 *   is off and names are decoded here, because yauzl's own decoding refuses an
 *   archive holding an absolute or '..' name - exactly the archive worth
 *   looking into before extracting it.
 * - tar: headers are read where they lie and the data between them is skipped
 *   by position, so listing a multi-gigabyte backup reads a few kilobytes.
 * - compressed tar: there is no index, so the whole stream is inflated to
 *   find the headers. That is what the time budget is for. The compression is
 *   read from the file's first bytes (gzip, Zstandard), Brotli, which has no
 *   signature, from the name alone.
 *
 * Bounded every way: entries listed (the rest only counted), headers walked,
 * time, and the bytes of a pax or GNU long-name record held in memory. A
 * listing that hits a bound says so (`incomplete`) instead of failing.
 *
 * No listener and no side effects at require time, so tests import it.
 */

const zlib = require('node:zlib');
const { Readable } = require('node:stream');
const yauzl = require('yauzl');
const { FilesError } = require('./files-api');

// Entries a listing returns; the rest are counted and summed, not listed.
const MAX_ARCHIVE_ENTRIES = 2000;
// Headers walked (tar) or central-directory records read (zip) at most.
const MAX_ARCHIVE_HEADERS = 200000;
// Wall-clock time one listing may take. A gzipped tar is inflated whole, and
// on a Raspberry Pi that is the cost that matters.
const ARCHIVE_TIME_BUDGET_MS = 10 * 1000;
// Bytes of one pax header or GNU long name/link record read into memory.
// Real ones are a few hundred bytes; a bigger one is skipped.
const MAX_META_BYTES = 64 * 1024;

const BLOCK = 512;

// Formats that are zip files under another name: Python wheels, Java and
// Android packages, e-books, browser extensions, NuGet packages, and Office
// and OpenDocument files. Mirrored in public/files-sidebar.js.
const ZIP_EXTENSIONS = Object.freeze([
    'zip', 'whl', 'jar', 'apk', 'epub', 'xpi', 'nupkg',
    'docx', 'xlsx', 'pptx', 'odt', 'ods', 'odp',
]);
// Compressed tars by name, and the format each answers as.
const TAR_SUFFIXES = Object.freeze([
    ['.tar', 'tar'],
    ['.tar.gz', 'tar.gz'], ['.tgz', 'tar.gz'],
    ['.tar.zst', 'tar.zst'], ['.tzst', 'tar.zst'],
    ['.tar.br', 'tar.br'],
]);

/** The archive format a name's extension says, or null. */
function archiveFormat(name) {
    const lower = String(name).toLowerCase();
    const ext = /\.([a-z0-9]+)$/.exec(lower);
    if (ext && ZIP_EXTENSIONS.includes(ext[1])) return 'zip';
    for (const [suffix, format] of TAR_SUFFIXES) {
        if (lower.endsWith(suffix)) return format;
    }
    return null;
}

/** Read exactly `length` bytes at `position`, or fewer only at end of file. */
async function readFully(handle, buffer, offset, length, position) {
    let read = 0;
    while (read < length) {
        const { bytesRead } = await handle.read(buffer, offset + read, length - read, position + read);
        if (bytesRead === 0) break;
        read += bytesRead;
    }
    return read;
}

/**
 * The running result. add() counts every entry and keeps the first
 * maxEntries; stopped() is true once a bound is hit or the client left, and
 * from then on the walk ends where it is, with `incomplete` set.
 */
function createCollector({ maxEntries, maxHeaders, deadline, isAborted, now }) {
    const entries = [];
    let total = 0;
    let bytes = 0;
    let headers = 0;
    let incomplete = false;
    return {
        add(entry) {
            total++;
            if (entry.type === 'file') bytes += entry.size;
            if (entries.length < maxEntries) entries.push(entry);
        },
        // One header walked: the unit the header bound counts.
        walked() { headers++; },
        stopped() {
            if (incomplete) return true;
            if (headers >= maxHeaders || now() > deadline || isAborted()) incomplete = true;
            return incomplete;
        },
        // Set when the tar ended without its end-of-archive blocks.
        unterminated: false,
        result(format) {
            return {
                format, entries, total, bytes, truncated: total > entries.length, incomplete,
                unterminated: this.unterminated,
            };
        },
    };
}

// --- zip ---

/**
 * yauzl's random-access reader over a FileHandle the caller owns. Only
 * read() is used (listing opens no entry streams), and close() is yauzl's
 * default no-op, so yauzl can never close the caller's descriptor.
 */
class HandleReader extends yauzl.RandomAccessReader {
    constructor(handle) {
        super();
        this.handle = handle;
    }

    read(buffer, offset, length, position, callback) {
        readFully(this.handle, buffer, offset, length, position).then((n) => callback(null, n), callback);
    }

    _readStreamForRange() {
        throw new Error('entry streams are not read when listing');
    }
}

// Unix file type bits, as zip tools made on Unix keep them in the top half of
// the external attributes.
const S_IFMT = 0o170000;
const S_IFLNK = 0o120000;
const S_IFDIR = 0o040000;

function zipEntryType(entry, name) {
    const madeOnUnix = (entry.versionMadeBy >> 8) === 3;
    const mode = (entry.externalFileAttributes >>> 16) & S_IFMT;
    if (madeOnUnix && mode === S_IFLNK) return 'link';
    if (name.endsWith('/') || (madeOnUnix && mode === S_IFDIR)) return 'dir';
    return 'file';
}

async function listZip(handle, size, collector) {
    let zip;
    try {
        zip = await new Promise((resolve, reject) => {
            yauzl.fromRandomAccessReader(new HandleReader(handle), size, {
                lazyEntries: true,
                autoClose: false,
                decodeStrings: false,
                validateEntrySizes: false,
            }, (err, opened) => (err ? reject(err) : resolve(opened)));
        });
    } catch (err) {
        throw new FilesError(422, `Not a zip archive, or damaged (${err.message})`);
    }
    try {
        await new Promise((resolve, reject) => {
            zip.on('error', (err) => reject(new FilesError(422, `Damaged zip archive (${err.message})`)));
            zip.on('end', resolve);
            zip.on('entry', (entry) => {
                // Every step guarded: a throw in this listener would be
                // uncaught, and take the wrapper down with it.
                try {
                    collector.walked();
                    const name = yauzl.getFileNameLowLevel(entry.generalPurposeBitFlag, entry.fileNameRaw, entry.extraFields, false);
                    const type = zipEntryType(entry, name);
                    let mtime = null;
                    try { mtime = entry.getLastModDate().getTime(); } catch { /* no date */ }
                    collector.add({
                        name: type === 'dir' ? name.replace(/\/+$/, '') : name,
                        type,
                        size: type === 'file' ? entry.uncompressedSize : 0,
                        mtime: Number.isFinite(mtime) ? mtime : null,
                    });
                    if (collector.stopped()) return resolve();
                    zip.readEntry();
                } catch (err) {
                    reject(new FilesError(422, `Damaged zip archive (${err.message})`));
                }
            });
            zip.readEntry();
        });
    } finally {
        zip.close();
    }
}

// --- tar ---

const isZeroBlock = (block) => block.every((b) => b === 0);

// A NUL-terminated string field, as UTF-8 (anything else shows as U+FFFD).
function field(block, offset, length) {
    const raw = block.subarray(offset, offset + length);
    const end = raw.indexOf(0);
    return raw.subarray(0, end === -1 ? raw.length : end).toString('utf8');
}

/**
 * A numeric field: octal text (NUL- or space-terminated), or GNU's base-256
 * when the top bit of its first byte is set (sizes over 8 GB). A negative
 * base-256 number, or one past Number's safe range, is 0 / NaN: the caller
 * treats NaN as damage.
 */
function numeric(block, offset, length) {
    if (block[offset] & 0x80) {
        if (block[offset] & 0x40) return 0;   // negative: only ever a date
        let value = block[offset] & 0x3f;
        for (let i = 1; i < length; i++) value = value * 256 + block[offset + i];
        return Number.isSafeInteger(value) ? value : NaN;
    }
    const text = field(block, offset, length).trim();
    if (text === '') return 0;
    return /^[0-7]+$/.test(text) ? parseInt(text, 8) : NaN;
}

// The header checksum: every byte summed with the checksum field read as
// spaces. Old tars summed signed bytes, and either sum is accepted.
function checksumOk(block) {
    const stored = numeric(block, 148, 8);
    if (!Number.isFinite(stored)) return false;
    let unsigned = 0;
    let signed = 0;
    for (let i = 0; i < BLOCK; i++) {
        const b = i >= 148 && i < 156 ? 0x20 : block[i];
        unsigned += b;
        signed += b > 127 ? b - 256 : b;
    }
    return stored === unsigned || stored === signed;
}

/** A pax extended header's records ("<len> <key>=<value>\n") as an object. */
function parsePax(data) {
    const out = {};
    let at = 0;
    while (at < data.length) {
        const space = data.indexOf(0x20, at);
        if (space === -1) break;
        const len = parseInt(data.subarray(at, space).toString('ascii'), 10);
        if (!Number.isInteger(len) || len <= space - at || at + len > data.length) break;
        const record = data.subarray(space + 1, at + len - 1).toString('utf8');   // drops the '\n'
        const eq = record.indexOf('=');
        if (eq > 0) out[record.slice(0, eq)] = record.slice(eq + 1);
        at += len;
    }
    return out;
}

// Types whose size field announces no data in the archive.
const NO_DATA = new Set(['1', '2', '3', '4', '5', '6']);
const FILE_TYPES = new Set(['0', '7', '\0']);

function tarEntryType(flag, name) {
    if (FILE_TYPES.has(flag)) return name.endsWith('/') ? 'dir' : 'file';   // pre-POSIX folders
    if (flag === '5') return 'dir';
    if (flag === '1' || flag === '2') return 'link';
    return 'other';
}

/**
 * A tar read in place: headers at their offsets, data skipped by position.
 * read(n) returns up to n bytes (fewer only at the end); skip(n) moves past n
 * and says whether they were there.
 */
function positionalSource(handle, size) {
    let position = 0;
    return {
        async read(n) {
            const buffer = Buffer.alloc(Math.min(n, Math.max(size - position, 0)));
            const got = await readFully(handle, buffer, 0, buffer.length, position);
            position += got;
            return buffer.subarray(0, got);
        },
        async skip(n) {
            position += n;
            return position <= size;
        },
        // Where the next byte is: after a header, where its entry's data
        // starts (findTarEntry).
        offset: () => position,
        close() {},
    };
}

/**
 * A tar read from a stream (the inflated .tar.gz): skipping means reading.
 * skip() checks `stopped` between chunks, so one huge entry cannot run the
 * listing past its time budget; it returns null when it was stopped.
 */
function streamSource(readable) {
    const chunks = readable[Symbol.asyncIterator]();
    let pending = Buffer.alloc(0);
    let ended = false;
    async function more() {
        const { value, done } = await chunks.next();
        if (done) ended = true;
        else pending = pending.length ? Buffer.concat([pending, value]) : value;
    }
    return {
        async read(n) {
            while (pending.length < n && !ended) await more();
            const out = pending.subarray(0, n);
            pending = pending.subarray(out.length);
            return out;
        },
        async skip(n, stopped = () => false) {
            let left = n;
            while (left > 0) {
                if (stopped()) return null;
                if (!pending.length) {
                    if (ended) return false;
                    await more();
                    continue;
                }
                const k = Math.min(left, pending.length);
                pending = pending.subarray(k);
                left -= k;
            }
            return true;
        },
        offset: () => null,
        close() {
            readable.destroy();
        },
    };
}

const damaged = (why) => new FilesError(422, `Not a tar archive, or damaged (${why})`);

/**
 * Walk a tar's headers into `collector`. An archive that simply stops
 * between entries, without the zero blocks that end a tar, is listed as far
 * as it goes with `collector.unterminated` set: GNU tar, bsdtar and Python
 * all write them, so it was most likely cut short. For a plain tar this is
 * the only sign of a cut; so it is for Zstandard on Node before 24, whose
 * decoder ends quietly on a truncated stream (Node 24 reports Z_BUF_ERROR).
 */
async function listTar(source, collector) {
    // Carried from a GNU long-name/link or pax record to the entry after it.
    let longName = null;
    let longLink = null;
    let pax = {};
    let first = true;
    for (;;) {
        if (collector.stopped()) return;
        const header = await source.read(BLOCK);
        if (header.length === 0) {
            if (first && source.offset() === null) throw damaged('the compressed stream unpacks to nothing');
            collector.unterminated = true;
            return;
        }
        if (header.length < BLOCK) throw damaged('it ends inside a header');
        if (isZeroBlock(header)) return;
        if (!checksumOk(header)) throw damaged(first ? 'no tar header at the start' : 'a header checksum does not match');
        first = false;
        collector.walked();

        const flag = String.fromCharCode(header[156]);
        let size = numeric(header, 124, 12);
        if (!Number.isFinite(size)) throw damaged('a size field is not a number');
        if (pax.size !== undefined && /^\d+$/.test(pax.size)) size = Number(pax.size);
        const dataBytes = NO_DATA.has(flag) ? 0 : size;
        const padded = Math.ceil(dataBytes / BLOCK) * BLOCK;

        if (flag === 'L' || flag === 'K' || flag === 'x' || flag === 'g') {
            if (dataBytes <= MAX_META_BYTES) {
                const data = (await source.read(padded)).subarray(0, dataBytes);
                if (data.length < dataBytes) throw damaged('it ends inside a header');
                const text = () => field(data, 0, data.length);
                if (flag === 'L') longName = text();
                else if (flag === 'K') longLink = text();
                else if (flag === 'x') pax = parsePax(data);
                // 'g' (global pax) holds nothing a listing shows.
            } else {
                const skipped = await source.skip(padded, () => collector.stopped());
                if (skipped === null) return;
                if (!skipped) throw damaged('it ends inside an entry');
            }
            continue;
        }

        const ustar = field(header, 257, 6) === 'ustar';
        const prefix = ustar ? field(header, 345, 155) : '';
        const headerName = prefix ? `${prefix}/${field(header, 0, 100)}` : field(header, 0, 100);
        const name = pax.path ?? longName ?? headerName;
        const type = tarEntryType(flag, name);
        const entry = {
            name: type === 'dir' ? name.replace(/\/+$/, '') : name,
            type,
            size: type === 'file' ? size : 0,
            mtime: null,
        };
        const seconds = pax.mtime !== undefined && Number.isFinite(Number(pax.mtime)) ? Number(pax.mtime) : numeric(header, 136, 12);
        if (Number.isFinite(seconds) && seconds > 0) entry.mtime = Math.round(seconds * 1000);
        if (type === 'link') entry.target = pax.linkpath ?? longLink ?? field(header, 157, 100);
        collector.add(entry, source.offset());
        longName = null;
        longLink = null;
        pax = {};

        const skipped = await source.skip(padded, () => collector.stopped());
        if (skipped === null) return;
        if (!skipped) throw damaged('it ends inside an entry');
    }
}

// How a tar is compressed, from its first four bytes: gzip and Zstandard
// carry a signature. Brotli carries none, so a name ending .tar.br is the
// only sign of it. Anything else is read as a plain tar.
function compressionOf(magic, format) {
    if (magic[0] === 0x1f && magic[1] === 0x8b) return 'gzip';
    if (magic.length === 4 && magic.readUInt32LE(0) === 0xfd2fb528) return 'zstd';
    if (format === 'tar.br') return 'brotli';
    return null;
}
const TAR_FORMAT = { gzip: 'tar.gz', zstd: 'tar.zst', brotli: 'tar.br' };

function decompressor(compression) {
    if (compression === 'gzip') return zlib.createGunzip();
    if (compression === 'brotli') return zlib.createBrotliDecompress();
    // Zstandard arrived in Node 22.15; the image's Node has it.
    if (typeof zlib.createZstdDecompress !== 'function') {
        throw new FilesError(422, 'Zstandard archives need a newer Node.js than this one');
    }
    return zlib.createZstdDecompress();
}

/**
 * A window onto `size` bytes of `handle` from `start`: what listArchive needs
 * of a FileHandle (read, createReadStream), so an archive stored in a tar is
 * listed in place. Reads past the window end there, as at end of file. Never
 * closes the handle underneath.
 */
function sliceHandle(handle, start, size) {
    return {
        async read(buffer, offset, length, position) {
            const n = Math.max(0, Math.min(length, size - position));
            if (n === 0) return { bytesRead: 0, buffer };
            return handle.read(buffer, offset, n, start + position);
        },
        createReadStream({ autoClose = true } = {}) {
            if (autoClose) throw new Error('a slice never closes the handle under it');
            if (size === 0) return Readable.from([]);
            return handle.createReadStream({ start, end: start + size - 1, autoClose: false });
        },
    };
}

/**
 * List the archive open on `handle` (`size` bytes) as `format` (from
 * archiveFormat). A tar's compression is read from its first bytes, so a
 * plain tar named .tar.gz lists as 'tar' and a gzipped one named .tar as
 * 'tar.gz'. Resolves to
 * { format, entries: [{ name, type, size, mtime, target? }], total, bytes,
 *   truncated, incomplete }; rejects with a FilesError (422) for an archive
 * it cannot read. `isAborted` ends the walk early, as a bound does.
 */
async function listArchive(handle, size, format, {
    maxEntries = MAX_ARCHIVE_ENTRIES,
    maxHeaders = MAX_ARCHIVE_HEADERS,
    timeBudgetMs = ARCHIVE_TIME_BUDGET_MS,
    isAborted = () => false,
    now = () => performance.now(),
} = {}) {
    const collector = createCollector({ maxEntries, maxHeaders, deadline: now() + timeBudgetMs, isAborted, now });
    if (format === 'zip') {
        await listZip(handle, size, collector);
        return collector.result('zip');
    }
    const magic = Buffer.alloc(4);
    const got = await readFully(handle, magic, 0, 4, 0);
    const compression = compressionOf(magic.subarray(0, got), format);
    if (!compression) {
        try {
            await listTar(positionalSource(handle, size), collector);
        } catch (err) {
            // Named compressed, and neither compressed nor a tar: most
            // likely a backup made with a password (Home Assistant encrypts
            // each app's .tar.gz inside it).
            if (format !== 'tar' && /no tar header at the start/.test(err.message)) {
                throw new FilesError(422, 'Neither compressed nor a tar archive. If it comes from a password-protected backup, it is encrypted, and only Home Assistant can read it.');
            }
            throw err;
        }
        return collector.result('tar');
    }
    const stream = decompressor(compression);
    // From byte 0 explicitly, not the handle's file position. autoClose off:
    // the handle is the caller's to close.
    const raw = handle.createReadStream({ start: 0, autoClose: false });
    const inflated = raw.pipe(stream);
    raw.on('error', (err) => inflated.destroy(err));
    const source = streamSource(inflated);
    const label = { gzip: 'gzip', zstd: 'Zstandard', brotli: 'Brotli' }[compression];
    try {
        await listTar(source, collector);
    } catch (err) {
        if (err instanceof FilesError) throw err;
        throw new FilesError(422, `Damaged ${label} stream (${err.code || err.message})`);
    } finally {
        source.close();
        raw.destroy();
    }
    return collector.result(TAR_FORMAT[compression]);
}

/**
 * Find a file entry named `name` in the plain tar open on `handle`:
 * { offset, size } of its data, the first entry so named. Walks headers
 * only, under the same bounds as a listing. A compressed tar, a zip, a
 * missing name or one that is not a regular file are each a FilesError.
 */
async function findTarEntry(handle, size, name, {
    maxHeaders = MAX_ARCHIVE_HEADERS,
    timeBudgetMs = ARCHIVE_TIME_BUDGET_MS,
    isAborted = () => false,
    now = () => performance.now(),
} = {}) {
    const magic = Buffer.alloc(4);
    const got = await readFully(handle, magic, 0, 4, 0);
    if (compressionOf(magic.subarray(0, got), 'tar')) {
        throw new FilesError(422, 'Archives can be opened only inside a plain .tar, not a compressed one');
    }
    const deadline = now() + timeBudgetMs;
    let headers = 0;
    let found = null;
    let stopped = false;
    const finder = {
        add(entry, offset) {
            if (found || entry.name !== name) return;
            if (entry.type !== 'file') throw new FilesError(422, 'That entry is not a file');
            found = { offset, size: entry.size };
        },
        walked() { headers++; },
        stopped() {
            if (found) return true;
            if (headers >= maxHeaders || now() > deadline || isAborted()) stopped = true;
            return stopped;
        },
    };
    await listTar(positionalSource(handle, size), finder);
    if (found) {
        if (found.offset + found.size > size) throw new FilesError(422, 'That entry is cut short in the archive');
        return found;
    }
    if (stopped) throw new FilesError(422, 'The archive is too large to search through in time');
    throw new FilesError(404, 'No such entry in the archive');
}

/**
 * List the archive stored as entry `name` of the plain tar on `handle`.
 * Its format comes from the entry's name, like a file's; the listing's
 * bounds apply to the inner walk.
 */
async function listNestedArchive(handle, size, name, options = {}) {
    const format = archiveFormat(name);
    if (!format) throw new FilesError(415, 'That entry is not an archive the preview can list');
    const { offset, size: innerSize } = await findTarEntry(handle, size, name, options);
    return listArchive(sliceHandle(handle, offset, innerSize), innerSize, format, options);
}

module.exports = {
    archiveFormat,
    listArchive,
    listNestedArchive,
    findTarEntry,
    sliceHandle,
    ZIP_EXTENSIONS,
    parsePax,
    MAX_ARCHIVE_ENTRIES,
    MAX_ARCHIVE_HEADERS,
    ARCHIVE_TIME_BUDGET_MS,
    MAX_META_BYTES,
};
