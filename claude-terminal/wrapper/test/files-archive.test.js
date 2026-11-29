'use strict';

// Archive listings for the Files preview (files-archive.js, GET /archive):
// zip through yauzl, tar and tar.gz through the built-in header walker.
// Real archives come from GNU tar and yazl, in each of tar's header formats
// (gnu long names, pax, ustar prefixes); damaged and hostile ones are built
// by hand. Also the route's guards, bounds and cleanup, and the browser's
// formatting of a listing. Fixture: files-download-fixture.js.

const { test } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');
const { execFileSync } = require('node:child_process');
const yazl = require('yazl');
const { listArchive, archiveFormat, parsePax, MAX_META_BYTES } = require('../files-archive.js');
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
function tar(name, flags, members = ['dir']) {
    execFileSync('tar', [...flags, '-cf', path.join(archives, name), '-C', src, ...members]);
}
tar('gnu.tar', ['--format=gnu']);
tar('pax.tar', ['--format=pax']);
// ustar has no long names, only a 155-byte prefix: DEEP fits it, LONG would not.
tar('ustar.tar', ['--format=ustar'], [DEEP]);
tar('gnu.tar.gz', ['--format=gnu', '-z']);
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
    assert.deepStrictEqual((await list('no-end.tar')).entries.map((e) => e.name), ['x.txt']);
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
