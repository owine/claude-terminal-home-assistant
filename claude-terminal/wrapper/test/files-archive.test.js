'use strict';

// Archive listings for the Files preview (files-archive.js, GET /archive):
// zip through yauzl, tar and tar.gz through the built-in header walker.
// Real archives come from the system tar and yazl, in each of tar's header
// formats (gnu long names, pax, ustar prefixes); damaged and hostile ones are built
// by hand. Also the route's guards, bounds and cleanup, and the browser's
// formatting of a listing. Fixture: files-download-fixture.js.

const { test } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');
const { execFileSync } = require('node:child_process');
const yazl = require('yazl');
const {
    listArchive, listNestedArchive, findTarEntry, sliceHandle, archiveFormat, parsePax, MAX_META_BYTES, ZIP_EXTENSIONS,
} = require('../files-archive.js');
const { createFilesApi } = require('../files-api.js');
const { createZipSlots } = require('../files-download.js');
const helpers = require('../public/files-sidebar.js');
const { root, withServer, q, openFds } = require('./files-download-fixture.js');

const MTIME = new Date('2025-06-01T12:00:00Z');
const LONG = 'a-name-longer-than-one-hundred-characters-'.repeat(3) + 'end.yaml';

// The tree the tar archives are made of, outside /config's listing.
const src = path.join(root, '..', 'src');
function srcFile(rel, content) {
    const full = path.join(src, rel);
    fs.mkdirSync(path.dirname(full), { recursive: true });
    fs.writeFileSync(full, content);
    fs.utimesSync(full, MTIME, MTIME);
}
srcFile('dir/a.yaml', 'a: 1\n');
srcFile('dir/empty.txt', '');
srcFile(`dir/${LONG}`, 'long\n');
srcFile('dir/ünïcödé.txt', 'u\n');
srcFile(`dir/${'deep/'.repeat(25)}leaf.txt`, 'deep\n');   // over 100 chars: ustar's prefix (DEEP)
fs.symlinkSync('a.yaml', path.join(src, 'dir', 'link.yaml'));
fs.linkSync(path.join(src, 'dir', 'a.yaml'), path.join(src, 'dir', 'hard.yaml'));

const archives = path.join(root, 'archives');
fs.mkdirSync(archives, { recursive: true });
const DEEP = `dir/${'deep/'.repeat(25)}leaf.txt`;
// The GNU format (././@LongLink records) is "gnu" to GNU tar (CI, Linux) and
// "gnutar" to bsdtar (macOS's tar); either writes the same headers.
const GNU = /GNU tar/.test(execFileSync('tar', ['--version'], { encoding: 'utf8' }))
    ? '--format=gnu' : '--format=gnutar';
function tar(name, flags, members = ['dir']) {
    execFileSync('tar', [...flags, '-cf', path.join(archives, name), '-C', src, ...members]);
}
tar('gnu.tar', [GNU]);
tar('pax.tar', ['--format=pax']);
// ustar has no long names, only a 155-byte prefix: DEEP fits it, LONG would not.
tar('ustar.tar', ['--format=ustar'], [DEEP]);
tar('gnu.tar.gz', [GNU, '-z']);
tar('pax.tgz', ['--format=pax', '-z']);
fs.copyFileSync(path.join(archives, 'gnu.tar'), path.join(archives, 'plain-named.tar.gz'));

async function zip(name, add) {
    const z = new yazl.ZipFile();
    add(z);
    z.end();
    const chunks = [];
    for await (const chunk of z.outputStream) chunks.push(chunk);
    const buffer = Buffer.concat(chunks);
    fs.writeFileSync(path.join(archives, name), buffer);
    return buffer;
}

async function list(name, options) {
    const handle = await fs.promises.open(path.join(archives, name), 'r');
    try {
        const { size } = await handle.stat();
        return await listArchive(handle, size, archiveFormat(name), options);
    } finally {
        await handle.close();
    }
}

const byName = (listing) => Object.fromEntries(listing.entries.map((e) => [e.name, e]));

// The entries every tar of `src/dir` must show, whatever its header format.
function assertTarOfDir(listing) {
    const e = byName(listing);
    assert.strictEqual(e.dir.type, 'dir');
    // a.yaml and hard.yaml are one file: tar stores whichever it meets
    // first, and the other as a hard link to it.
    const pair = [e['dir/a.yaml'], e['dir/hard.yaml']];
    const stored = pair.find((x) => x.type === 'file');
    const linked = pair.find((x) => x.type === 'link');
    assert.deepStrictEqual({ ...stored, name: null }, { name: null, type: 'file', size: 5, mtime: MTIME.getTime() });
    assert.deepStrictEqual([linked.size, linked.target], [0, stored.name]);
    assert.strictEqual(e['dir/empty.txt'].size, 0);
    assert.strictEqual(e[`dir/${LONG}`].size, 5);
    assert.strictEqual(e['dir/ünïcödé.txt'].type, 'file');
    assert.strictEqual(e[DEEP].size, 5);
    assert.deepStrictEqual([e['dir/link.yaml'].type, e['dir/link.yaml'].target], ['link', 'a.yaml']);
    assert.strictEqual(listing.total, listing.entries.length);
    assert.strictEqual(listing.truncated, false);
    assert.strictEqual(listing.incomplete, false);
    assert.strictEqual(listing.unterminated, false);
}

test('tar: GNU, pax and ustar headers all list the same tree', async () => {
    for (const name of ['gnu.tar', 'pax.tar']) {
        const listing = await list(name);
        assert.strictEqual(listing.format, 'tar', name);
        assertTarOfDir(listing);
    }
    const ustar = await list('ustar.tar');
    assert.deepStrictEqual(ustar.entries.map((e) => [e.name, e.size]), [[DEEP, 5]], 'the prefix is joined to the name');
});

test('tar.gz and .tgz are inflated and listed; a plain tar named .tar.gz still lists', async () => {
    for (const name of ['gnu.tar.gz', 'pax.tgz']) {
        const listing = await list(name);
        assert.strictEqual(listing.format, 'tar.gz', name);
        assertTarOfDir(listing);
    }
    assert.strictEqual((await list('plain-named.tar.gz')).format, 'tar');
});

test('tar: bytes sums the files only; entries past maxEntries are counted, not listed', async () => {
    const full = await list('gnu.tar');
    const files = full.entries.filter((e) => e.type === 'file');
    assert.strictEqual(full.bytes, files.reduce((n, e) => n + e.size, 0));
    const cut = await list('gnu.tar', { maxEntries: 2 });
    assert.strictEqual(cut.entries.length, 2);
    assert.strictEqual(cut.total, full.total);
    assert.strictEqual(cut.bytes, full.bytes);
    assert.strictEqual(cut.truncated, true);
    assert.strictEqual(cut.incomplete, false);
});

test('tar: a bound or a client that left stops the walk early, marked incomplete', async () => {
    for (const options of [{ maxHeaders: 2 }, { timeBudgetMs: -1 }, { isAborted: () => true }]) {
        for (const name of ['gnu.tar', 'gnu.tar.gz']) {
            const listing = await list(name, options);
            assert.strictEqual(listing.incomplete, true, `${name} ${JSON.stringify(Object.keys(options))}`);
            assert.ok(listing.total < 9, name);
        }
    }
});

// --- hand-built tars ---

function header(name, { size = 0, type = '0', sizeField = null } = {}) {
    const h = Buffer.alloc(512);
    h.write(name, 0, 100);
    h.write('0000644\0', 100);
    h.write('0000000\0', 108);
    h.write('0000000\0', 116);
    if (sizeField) sizeField.copy(h, 124);
    else h.write(size.toString(8).padStart(11, '0') + '\0', 124);
    h.write('14777777777\0', 136);
    h.write(type, 156);
    h.write('ustar\0', 257);
    h.write('00', 263);
    h.fill(0x20, 148, 156);
    let sum = 0;
    for (const b of h) sum += b;
    h.write(sum.toString(8).padStart(6, '0') + '\0 ', 148);
    return h;
}
const pad = (data) => Buffer.concat([data, Buffer.alloc((512 - (data.length % 512)) % 512)]);
const END = Buffer.alloc(1024);
const writeTar = (name, ...parts) => fs.writeFileSync(path.join(archives, name), Buffer.concat(parts));

test('tar: an archive without its end blocks lists what it has', async () => {
    writeTar('no-end.tar', header('x.txt', { size: 3 }), pad(Buffer.from('abc')));
    const listing = await list('no-end.tar');
    assert.deepStrictEqual(listing.entries.map((e) => e.name), ['x.txt']);
    assert.strictEqual(listing.unterminated, true, 'flagged as possibly cut short');
    assert.match(helpers.formatArchiveListing(listing).text, /may be cut short/);
});

test('tar: anything that is not one, or is cut short, is a 422 naming why', async () => {
    fs.writeFileSync(path.join(archives, 'text.tar'), 'just some text\n'.repeat(100));
    writeTar('short-header.tar', header('x.txt').subarray(0, 300));
    writeTar('short-entry.tar', header('x.txt', { size: 4096 }), Buffer.alloc(512));
    const bad = header('y.txt');
    bad[0] ^= 1;   // checksum no longer matches
    writeTar('bad-sum.tar', header('x.txt'), bad, END);
    fs.writeFileSync(path.join(archives, 'garbage.tar.gz'), Buffer.concat([Buffer.from([0x1f, 0x8b]), Buffer.alloc(100, 7)]));
    const gz = zlib.gzipSync(Buffer.concat([header('x.txt', { size: 100000 }), Buffer.alloc(100000)]));
    fs.writeFileSync(path.join(archives, 'cut.tar.gz'), gz.subarray(0, gz.length - 20));
    const expected = {
        'text.tar': /no tar header at the start/,
        'short-header.tar': /ends inside a header/,
        'short-entry.tar': /ends inside an entry/,
        'bad-sum.tar': /checksum does not match/,
        'garbage.tar.gz': /Damaged gzip stream/,
        'cut.tar.gz': /Damaged gzip stream|ends inside/,
    };
    for (const [name, message] of Object.entries(expected)) {
        await assert.rejects(list(name), (err) => {
            assert.strictEqual(err.status, 422, `${name}: ${err.message}`);
            assert.match(err.message, message, name);
            return true;
        });
    }
});

test('tar: a pax record over the memory bound is skipped, not read', async () => {
    const big = Buffer.alloc(MAX_META_BYTES + 1, 0x41);
    writeTar('big-pax.tar', header('PaxHeaders/x', { size: big.length, type: 'x' }), pad(big),
        header('after.txt', { size: 1 }), pad(Buffer.from('z')), END);
    assert.deepStrictEqual((await list('big-pax.tar')).entries.map((e) => e.name), ['after.txt']);
});

test('tar: a GNU base-256 size (over 8 GB) is read, and its data skipped by position', async () => {
    const nine = 9 * 1024 ** 3;
    const field = Buffer.alloc(12);
    field[0] = 0x80;
    field.writeUIntBE(nine, 6, 6);
    const file = path.join(archives, 'huge.tar');
    writeTar('huge.tar', header('disk.img', { sizeField: field }));
    fs.truncateSync(file, 512 + nine + 1024);   // sparse: the zero blocks end it
    const listing = await list('huge.tar');
    assert.deepStrictEqual(listing.entries.map((e) => [e.name, e.size]), [['disk.img', nine]]);
    fs.unlinkSync(file);
});

test('parsePax: records by their length, utf-8 values, malformed tails ignored', () => {
    const rec = (k, v) => {
        const body = ` ${k}=${v}\n`;
        let len = Buffer.byteLength(body) + 1;
        if (String(len).length + Buffer.byteLength(body) !== len) len += 1;
        return `${len}${body}`;
    };
    const data = Buffer.from(rec('path', 'ü/a=b.txt') + rec('mtime', '1.5') + '99 truncated');
    assert.deepStrictEqual(parsePax(data), { path: 'ü/a=b.txt', mtime: '1.5' });
});

// --- zip ---

test('zip: names, folders, sizes, dates and symlinks from the central directory', async () => {
    await zip('a.zip', (z) => {
        z.addEmptyDirectory('docs/', { mtime: MTIME });
        z.addBuffer(Buffer.from('hello'), 'docs/hello.txt', { mtime: MTIME });
        z.addBuffer(Buffer.alloc(10000, 1), 'big.bin', { mtime: MTIME, compress: true });
        z.addBuffer(Buffer.from('hello.txt'), 'docs/link', { mtime: MTIME, mode: 0o120777 });
    });
    const listing = await list('a.zip');
    assert.strictEqual(listing.format, 'zip');
    const e = byName(listing);
    assert.deepStrictEqual(e.docs, { name: 'docs', type: 'dir', size: 0, mtime: MTIME.getTime() });
    assert.deepStrictEqual(e['docs/hello.txt'], { name: 'docs/hello.txt', type: 'file', size: 5, mtime: MTIME.getTime() });
    assert.strictEqual(e['big.bin'].size, 10000);
    assert.strictEqual(e['docs/link'].type, 'link');
    assert.strictEqual(listing.bytes, 10005);
    assert.strictEqual(listing.total, 4);
});

test("zip: a '..' name is listed, not refused: that is the archive worth looking into", async () => {
    const buffer = await zip('evil.zip', (z) => z.addBuffer(Buffer.from('x'), 'xx/xx/escape.sh'));
    const evil = Buffer.from(buffer.toString('latin1').replaceAll('xx/xx/escape.sh', '../../escape.sh'), 'latin1');
    fs.writeFileSync(path.join(archives, 'evil.zip'), evil);
    assert.deepStrictEqual((await list('evil.zip')).entries.map((e) => e.name), ['../../escape.sh']);
});

test('zip: entries past maxEntries are counted; bounds stop it early', async () => {
    await zip('many.zip', (z) => {
        for (let i = 0; i < 50; i++) z.addBuffer(Buffer.from('ab'), `f${i}.txt`);
    });
    const cut = await list('many.zip', { maxEntries: 10 });
    assert.deepStrictEqual([cut.entries.length, cut.total, cut.bytes, cut.truncated, cut.incomplete], [10, 50, 100, true, false]);
    const stopped = await list('many.zip', { maxHeaders: 5 });
    assert.deepStrictEqual([stopped.total, stopped.incomplete], [5, true]);
});

test('zip: not a zip, or a truncated one, is a 422', async () => {
    fs.writeFileSync(path.join(archives, 'fake.zip'), 'not a zip at all');
    const real = fs.readFileSync(path.join(archives, 'a.zip'));
    fs.writeFileSync(path.join(archives, 'cut.zip'), real.subarray(0, real.length - 30));
    for (const name of ['fake.zip', 'cut.zip']) {
        await assert.rejects(list(name), (err) => err.status === 422 && /zip/.test(err.message));
    }
});

// --- the route ---

test('archive route: the listing as JSON, no-store, and the file closed after', async () => {
    const { ino } = fs.statSync(path.join(archives, 'gnu.tar.gz'));
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/archive?path=${q('archives/gnu.tar.gz')}`);
        assert.strictEqual(res.status, 200);
        assert.strictEqual(res.headers.get('cache-control'), 'no-store');
        assertTarOfDir(await res.json());
    });
    assert.strictEqual(openFds(ino), 0);
});

test('archive route: not an archive is a 415; a damaged one a 422, its file closed', async () => {
    const { ino } = fs.statSync(path.join(archives, 'text.tar'));
    await withServer({}, async (url) => {
        let res = await fetch(`${url}/archive?path=configuration.yaml`);
        assert.strictEqual(res.status, 415);
        assert.deepStrictEqual(await res.json(), { error: 'Not an archive the preview can list' });
        res = await fetch(`${url}/archive?path=a.zip&path=b.zip`);
        assert.strictEqual(res.status, 415);
        await res.arrayBuffer();
        res = await fetch(`${url}/archive?path=${q('archives/text.tar')}`);
        assert.strictEqual(res.status, 422);
        await res.arrayBuffer();
    });
    assert.strictEqual(openFds(ino), 0);
});

test('archive route: protected archives need protected=1; escapes are 404; cross-site refused', async () => {
    fs.mkdirSync(path.join(root, '.storage'), { recursive: true });
    fs.copyFileSync(path.join(archives, 'gnu.tar'), path.join(root, '.storage', 'backup.tar'));
    await withServer({}, async (url) => {
        let res = await fetch(`${url}/archive?path=${q('.storage/backup.tar')}`);
        assert.strictEqual(res.status, 403);
        await res.arrayBuffer();
        res = await fetch(`${url}/archive?path=${q('.storage/backup.tar')}&protected=1`);
        assert.strictEqual(res.status, 200);
        await res.json();
        res = await fetch(`${url}/archive?path=${q('../data/x.tar')}&protected=1`);
        assert.strictEqual(res.status, 404);
        await res.arrayBuffer();
        res = await fetch(`${url}/archive?path=${q('archives/gnu.tar')}`, { headers: { 'Sec-Fetch-Site': 'cross-site' } });
        assert.strictEqual(res.status, 403);
        await res.arrayBuffer();
    });
});

test('archive route: shares the zip budget, and gives its slot back', async () => {
    const zipSlots = createZipSlots(1);
    await withServer({ zipSlots }, async (url) => {
        assert.strictEqual(zipSlots.tryTake(), true);   // a zip is running
        let res = await fetch(`${url}/archive?path=${q('archives/gnu.tar')}`);
        assert.strictEqual(res.status, 429);
        await res.arrayBuffer();
        zipSlots.release();
        for (const p of ['archives/gnu.tar', 'archives/text.tar', 'archives/gnu.tar']) {
            res = await fetch(`${url}/archive?path=${q(p)}`);   // a failure frees it too
            assert.notStrictEqual(res.status, 429, p);
            await res.arrayBuffer();
        }
        assert.strictEqual(zipSlots.tryTake(), true);
        zipSlots.release();
    });
});

test('archive route: its bounds can be set (archiveLimits), and say incomplete', async () => {
    await withServer({ archiveLimits: { maxHeaders: 1 } }, async (url) => {
        const res = await fetch(`${url}/archive?path=${q('archives/gnu.tar')}`);
        const listing = await res.json();
        assert.strictEqual(listing.incomplete, true);
        assert.strictEqual(listing.total, 1);
    });
});

// --- the browser side ---

test('archiveFormat and previewKind agree on what is an archive', () => {
    for (const name of ['a.zip', 'A.TAR', 'b.tar.gz', 'c.TGZ']) {
        assert.ok(archiveFormat(name), name);
        assert.strictEqual(helpers.previewKind(name), 'archive', name);
    }
    for (const name of ['a.gz', 'a.tar.xz', 'a.zip.txt', 'tar', 'a.7z']) {
        assert.strictEqual(archiveFormat(name), null, name);
        assert.notStrictEqual(helpers.previewKind(name), 'archive', name);
    }
    assert.strictEqual(helpers.archiveUrl('/config/a b.zip', { protectedOn: true, base: 'api/scratchpad/x' }),
        'api/scratchpad/x/archive?path=%2Fconfig%2Fa%20b.zip&protected=1');
});

test('formatArchiveListing: a summary line, and one aligned line per entry', () => {
    const { meta, text } = helpers.formatArchiveListing({
        format: 'tar.gz', total: 4, bytes: 2048, truncated: true, incomplete: false,
        entries: [
            { name: 'dir', type: 'dir', size: 0, mtime: null },
            { name: 'dir/a.yaml', type: 'file', size: 2048, mtime: null },
            { name: 'dir/l', type: 'link', size: 0, mtime: null, target: 'a.yaml' },
        ],
    });
    assert.strictEqual(meta, 'tar.gz · 4 entries · 2.0 KB unpacked · listing the first 3');
    assert.deepStrictEqual(text.split('\n'), [
        `${' '.repeat(10)}  ${' '.repeat(16)}  dir/`,
        `    2.0 KB  ${' '.repeat(16)}  dir/a.yaml`,
        `${' '.repeat(10)}  ${' '.repeat(16)}  dir/l → a.yaml`,
    ]);
    const partial = helpers.formatArchiveListing({ format: 'tar', total: 1, bytes: 0, truncated: false, incomplete: true, entries: [] });
    assert.match(partial.meta, /1 entry so far/);
    assert.match(partial.text, /stopped early/);
    assert.strictEqual(helpers.formatArchiveListing({ format: 'zip', total: 0, bytes: 0, entries: [] }).text, '(empty archive)');
});

test('formatDuration: m:ss, h:mm:ss, and nothing for an unknown length', () => {
    assert.strictEqual(helpers.formatDuration(5), '0:05');
    assert.strictEqual(helpers.formatDuration(65.4), '1:05');
    assert.strictEqual(helpers.formatDuration(3725), '1:02:05');
    assert.strictEqual(helpers.formatDuration(Infinity), '');
    assert.strictEqual(helpers.formatDuration(NaN), '');
});

// --- more formats: zip under other names, Zstandard and Brotli tars ---

test('zip under other names: a wheel, a jar, a docx all list as zip', async () => {
    for (const name of ['pkg-1.0-py3-none-any.whl', 'app.jar', 'letter.DOCX']) {
        await zip(name, (z) => z.addBuffer(Buffer.from('x'), 'META-INF/MANIFEST.MF'));
        const listing = await list(name);
        assert.strictEqual(listing.format, 'zip', name);
        assert.deepStrictEqual(listing.entries.map((e) => e.name), ['META-INF/MANIFEST.MF'], name);
    }
});

test('tar.zst, .tzst and tar.br are decompressed and listed', async () => {
    const plain = fs.readFileSync(path.join(archives, 'gnu.tar'));
    fs.writeFileSync(path.join(archives, 'a.tar.zst'), zlib.zstdCompressSync(plain));
    fs.writeFileSync(path.join(archives, 'a.tzst'), zlib.zstdCompressSync(plain));
    fs.writeFileSync(path.join(archives, 'a.tar.br'), zlib.brotliCompressSync(plain));
    for (const [name, format] of [['a.tar.zst', 'tar.zst'], ['a.tzst', 'tar.zst'], ['a.tar.br', 'tar.br']]) {
        const listing = await list(name);
        assert.strictEqual(listing.format, format, name);
        assertTarOfDir(listing);
    }
});

test('compression is read from the bytes: a gzipped tar named .tar lists as tar.gz', async () => {
    fs.copyFileSync(path.join(archives, 'gnu.tar.gz'), path.join(archives, 'misnamed.tar'));
    const listing = await list('misnamed.tar');
    assert.strictEqual(listing.format, 'tar.gz');
    assertTarOfDir(listing);
});

test('a damaged Zstandard or Brotli stream is a 422', async () => {
    const zst = zlib.zstdCompressSync(fs.readFileSync(path.join(archives, 'gnu.tar')));
    fs.writeFileSync(path.join(archives, 'bad.tar.zst'), zst.subarray(0, 20));
    fs.writeFileSync(path.join(archives, 'bad.tar.br'), Buffer.from('definitely not brotli at all, no'));
    const expected = {
        // Node 24's Zstandard decoder reports a cut stream (Z_BUF_ERROR);
        // Node 22's ends quietly, and the walk then finds no output at all
        // and says so. Either way it is a 422.
        'bad.tar.zst': /Damaged Zstandard stream|unpacks to nothing/,
        'bad.tar.br': /Damaged Brotli stream/,
    };
    for (const [name, message] of Object.entries(expected)) {
        await assert.rejects(list(name), (err) => {
            assert.strictEqual(err.status, 422, `${name}: ${err.message}`);
            assert.match(err.message, message, name);
            return true;
        });
    }
});

test('a Zstandard tar cut after some output is not passed off as whole', async () => {
    // Two files: the second's data is incompressible, so a cut inside the
    // compressed stream lands inside it.
    const parts = [header('first.txt', { size: 3 }), pad(Buffer.from('abc'))];
    const noise = require('node:crypto').randomBytes(200000);
    parts.push(header('noise.bin', { size: noise.length }), pad(noise), END);
    const zst = zlib.zstdCompressSync(Buffer.concat(parts));
    fs.writeFileSync(path.join(archives, 'cut.tar.zst'), zst.subarray(0, Math.floor(zst.length / 2)));
    // Node 24 reports the cut itself; on Node 22 the walk finds it.
    await assert.rejects(list('cut.tar.zst'),
        (err) => err.status === 422 && /Damaged Zstandard stream|ends inside an entry/.test(err.message));
});

test('a .tar.gz that is neither compressed nor a tar says it may be an encrypted backup', async () => {
    fs.writeFileSync(path.join(archives, 'secret.tar.gz'), Buffer.alloc(4096, 0xa5));
    await assert.rejects(list('secret.tar.gz'), (err) => err.status === 422 && /password-protected backup/.test(err.message));
    // A plain .tar keeps the plain message.
    await assert.rejects(list('text.tar'), (err) => err.status === 422 && /no tar header at the start/.test(err.message));
});

// --- one level down: an archive stored in a plain tar ---

const backupSrc = path.join(root, '..', 'backup-src');
fs.mkdirSync(backupSrc, { recursive: true });
fs.copyFileSync(path.join(archives, 'gnu.tar.gz'), path.join(backupSrc, 'homeassistant.tar.gz'));
fs.writeFileSync(path.join(backupSrc, 'backup.json'), '{"slug": "x"}');
fs.mkdirSync(path.join(backupSrc, 'folder'));
const backupReady = (async () => {
    const buffer = await zip('inner.zip', (z) => z.addBuffer(Buffer.from('hi'), 'readme.txt'));
    fs.writeFileSync(path.join(backupSrc, 'addon.zip'), buffer);
    execFileSync('tar', [GNU, '-cf', path.join(archives, 'backup.tar'), '-C', backupSrc,
        'backup.json', 'homeassistant.tar.gz', 'addon.zip', 'folder']);
    execFileSync('tar', [GNU, '-czf', path.join(archives, 'backup-gz.tar.gz'), '-C', backupSrc, 'homeassistant.tar.gz']);
})();

async function nested(name, entry, options) {
    await backupReady;
    const handle = await fs.promises.open(path.join(archives, name), 'r');
    try {
        const { size } = await handle.stat();
        return await listNestedArchive(handle, size, entry, options);
    } finally {
        await handle.close();
    }
}

test('nested: a .tar.gz and a .zip inside a plain tar are listed in place', async () => {
    const inner = await nested('backup.tar', 'homeassistant.tar.gz');
    assert.strictEqual(inner.format, 'tar.gz');
    assertTarOfDir(inner);
    const zipInside = await nested('backup.tar', 'addon.zip');
    assert.strictEqual(zipInside.format, 'zip');
    assert.deepStrictEqual(zipInside.entries.map((e) => e.name), ['readme.txt']);
});

test('nested: a missing entry is 404; a folder 422; a non-archive 415; a compressed outer 422', async () => {
    const cases = [
        ['backup.tar', 'nope.tar.gz', 404, /No such entry/],
        ['backup.tar', 'folder.tar', 404, /No such entry/],
        ['backup.tar', 'backup.json', 415, /not an archive/],
        ['backup-gz.tar.gz', 'homeassistant.tar.gz', 422, /only inside a plain \.tar/],
    ];
    for (const [outer, entry, status, message] of cases) {
        await assert.rejects(nested(outer, entry), (err) => {
            assert.strictEqual(err.status, status, `${outer} ${entry}: ${err.message}`);
            assert.match(err.message, message);
            return true;
        });
    }
    // A folder entry named like an archive.
    fs.mkdirSync(path.join(backupSrc, 'dir.tar'));
    execFileSync('tar', [GNU, '-cf', path.join(archives, 'dirnamed.tar'), '-C', backupSrc, 'dir.tar']);
    await assert.rejects(nested('dirnamed.tar', 'dir.tar'), (err) => err.status === 422 && /not a file/.test(err.message));
});

test('nested: the search is bounded like a listing', async () => {
    await assert.rejects(nested('backup.tar', 'addon.zip', { maxHeaders: 1 }),
        (err) => err.status === 422 && /too large to search/.test(err.message));
});

test('findTarEntry: the offset and size of the data, which reads back as the file', async () => {
    await backupReady;
    const handle = await fs.promises.open(path.join(archives, 'backup.tar'), 'r');
    try {
        const { size } = await handle.stat();
        const found = await findTarEntry(handle, size, 'backup.json');
        const buffer = Buffer.alloc(found.size);
        await handle.read(buffer, 0, found.size, found.offset);
        assert.strictEqual(buffer.toString(), '{"slug": "x"}');
    } finally {
        await handle.close();
    }
});

test('sliceHandle: reads stop at the window, offsets are relative to it', async () => {
    const file = path.join(archives, 'digits.bin');
    fs.writeFileSync(file, '0123456789');
    const handle = await fs.promises.open(file, 'r');
    try {
        const slice = sliceHandle(handle, 3, 4);   // "3456"
        const buffer = Buffer.alloc(10);
        assert.strictEqual((await slice.read(buffer, 0, 10, 0)).bytesRead, 4);
        assert.strictEqual(buffer.subarray(0, 4).toString(), '3456');
        assert.strictEqual((await slice.read(buffer, 0, 10, 3)).bytesRead, 1);
        assert.strictEqual((await slice.read(buffer, 0, 10, 4)).bytesRead, 0);
        const chunks = [];
        for await (const chunk of slice.createReadStream({ autoClose: false })) chunks.push(chunk);
        assert.strictEqual(Buffer.concat(chunks).toString(), '3456');
        assert.throws(() => slice.createReadStream(), /never closes/);
        const empty = [];
        for await (const chunk of sliceHandle(handle, 3, 0).createReadStream({ autoClose: false })) empty.push(chunk);
        assert.deepStrictEqual(empty, []);
    } finally {
        await handle.close();
    }
});

test('archive route: entry= lists the archive inside; a bad entry is a 400', async () => {
    await backupReady;
    await withServer({}, async (url) => {
        let res = await fetch(`${url}/archive?path=${q('archives/backup.tar')}&entry=${q('homeassistant.tar.gz')}`);
        assert.strictEqual(res.status, 200);
        assertTarOfDir(await res.json());
        for (const bad of ['', 'x'.repeat(4097)]) {
            res = await fetch(`${url}/archive?path=${q('archives/backup.tar')}&entry=${q(bad)}`);
            assert.strictEqual(res.status, 400, `length ${bad.length}`);
            await res.arrayBuffer();
        }
        res = await fetch(`${url}/archive?path=${q('archives/backup.tar')}&entry=a&entry=b`);
        assert.strictEqual(res.status, 400);
        await res.arrayBuffer();
    });
});

test('opensInPlace: archives in a plain tar, at the top level only', () => {
    const file = (name) => ({ name, type: 'file', size: 1, mtime: null });
    const tarListing = { format: 'tar' };
    assert.strictEqual(helpers.opensInPlace(tarListing, file('homeassistant.tar.gz')), true);
    assert.strictEqual(helpers.opensInPlace(tarListing, file('addon.zip')), true);
    assert.strictEqual(helpers.opensInPlace(tarListing, file('backup.json')), false);
    assert.strictEqual(helpers.opensInPlace(tarListing, { name: 'x.tar', type: 'dir' }), false);
    assert.strictEqual(helpers.opensInPlace(tarListing, file('x.tar.gz'), true), false);
    for (const format of ['tar.gz', 'zip', 'tar.zst']) {
        assert.strictEqual(helpers.opensInPlace({ format }, file('x.tar.gz')), false, format);
    }
    const { rows } = helpers.formatArchiveListing({
        format: 'tar', total: 2, bytes: 2, entries: [file('a.tar.gz'), file('b.txt')],
    });
    assert.deepStrictEqual(rows.map((r) => r.open), ['a.tar.gz', null]);
});

test('archiveFormat and previewKind agree on the zip family and compressed tars', () => {
    assert.deepStrictEqual([...helpers.ZIP_EXTENSIONS].sort(), [...ZIP_EXTENSIONS].sort());
    for (const name of ['a.whl', 'b.EPUB', 'c.tar.zst', 'd.tzst', 'e.tar.br', 'f.odt']) {
        assert.ok(archiveFormat(name), name);
        assert.strictEqual(helpers.previewKind(name), 'archive', name);
    }
    for (const name of ['a.zst', 'a.br', 'a.tar.bz2', 'a.whl.txt']) {
        assert.strictEqual(archiveFormat(name), null, name);
        assert.notStrictEqual(helpers.previewKind(name), 'archive', name);
    }
});

// --- a single gzipped file, shown unpacked in the text preview ---

const gzApi = createFilesApi({ root });
const gz = (rel, data, options) => fs.writeFileSync(path.join(root, rel), zlib.gzipSync(data, options));

test('gz preview: the unpacked text, its original name and size', async () => {
    const text = 'line one\nline two\n';
    // gzipSync writes no name; build one with FNAME set by hand.
    const body = zlib.gzipSync(text);
    const named = Buffer.concat([body.subarray(0, 3), Buffer.from([body[3] | 0x08]), body.subarray(4, 10),
        Buffer.from('home-assistant.log\0', 'latin1'), body.subarray(10)]);
    fs.writeFileSync(path.join(root, 'home-assistant.log.1.gz'), named);
    const data = await gzApi.preview('home-assistant.log.1.gz');
    assert.strictEqual(data.binary, false);
    assert.strictEqual(data.content, text);
    assert.strictEqual(data.truncated, false);
    assert.deepStrictEqual(data.gzip, { name: 'home-assistant.log', unpacked: Buffer.byteLength(text), damaged: false });
    assert.strictEqual(data.size, named.length);
    assert.strictEqual(helpers.gzipNote(data.gzip), 'gzip of home-assistant.log · unpacks to 18 B');
});

test('gz preview: a bomb is cut at the preview limit, read no further', async () => {
    gz('bomb.txt.gz', Buffer.alloc(64 * 1024 * 1024, 'a'));   // 64 MB of 'a', ~64 KB packed
    const started = performance.now();
    const data = await gzApi.preview('bomb.txt.gz');
    assert.strictEqual(data.truncated, true);
    assert.strictEqual(data.content.length, data.limit);
    assert.strictEqual(data.gzip.unpacked, 64 * 1024 * 1024);
    assert.ok(performance.now() - started < 2000, 'inflated more than it needed');
});

test('gz preview: binary inside is binary; damage after some output shows that output', async () => {
    gz('blob.bin.gz', Buffer.from([0, 1, 2, 3, 0, 0, 255]));
    assert.strictEqual((await gzApi.preview('blob.bin.gz')).binary, true);
    const whole = zlib.gzipSync(Buffer.from('x'.repeat(200000) + 'END'));
    fs.writeFileSync(path.join(root, 'cut.log.gz'), whole.subarray(0, Math.floor(whole.length / 2)));
    const cut = await gzApi.preview('cut.log.gz');
    assert.strictEqual(cut.gzip.damaged, true);
    assert.ok(cut.content.length > 0 && !cut.content.includes('END'));
    assert.match(helpers.gzipNote(cut.gzip), /damaged/);
});

test('gz preview: not really gzip, or a .tar.gz, is previewed as the raw file', async () => {
    fs.writeFileSync(path.join(root, 'fake.gz'), 'plain text after all\n');
    const fake = await gzApi.preview('fake.gz');
    assert.strictEqual(fake.content, 'plain text after all\n');
    assert.strictEqual(fake.gzip, undefined);
    fs.copyFileSync(path.join(archives, 'gnu.tar.gz'), path.join(root, 'x.tar.gz'));
    const tarGz = await gzApi.preview('x.tar.gz');
    assert.strictEqual(tarGz.gzip, undefined);
    assert.strictEqual(tarGz.binary, true);
});
