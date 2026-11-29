'use strict';

// The preview's images (files-download.js, GET /view): one file inline, with
// its image type from the name and a sandbox CSP. Its headers, the same tiers
// and confinement as a download, the refusals (not an image, too large,
// cross-site) as JSON with no descriptor left open, and the browser helpers
// (public/files-sidebar.js) held in step with the server's list and limit.
// Fixture: files-download-fixture.js.

const { test } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const { imageType, IMAGE_TYPES, MAX_VIEW_BYTES } = require('../files-download.js');
const helpers = require('../public/files-sidebar.js');
const { write, withServer, q, openFds } = require('./files-download-fixture.js');

const PNG = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x00, 0xff, 0x10]);
const SVG = '<svg xmlns="http://www.w3.org/2000/svg" width="4" height="4"><script>alert(1)</script></svg>';
write('www/cam.png', PNG);
write('www/Snapshot.JPG', 'jpeg');
write('www/logo.svg', SVG);
write('www/notes.txt', 'not an image\n');
write('.storage/cam.png', PNG);
write('.git/x.png', PNG);

test('view: an image inline, with its type, sandboxed and never sniffed', async () => {
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('www/cam.png')}`);
        assert.strictEqual(res.status, 200);
        assert.strictEqual(res.headers.get('content-type'), 'image/png');
        assert.strictEqual(res.headers.get('content-disposition'), 'inline');
        assert.strictEqual(res.headers.get('content-length'), String(PNG.length));
        assert.strictEqual(res.headers.get('x-content-type-options'), 'nosniff');
        assert.strictEqual(res.headers.get('cross-origin-resource-policy'), 'same-origin');
        assert.strictEqual(res.headers.get('cache-control'), 'no-store');
        assert.match(res.headers.get('content-security-policy'), /default-src 'none'/);
        assert.match(res.headers.get('content-security-policy'), /\bsandbox\b/);
        assert.deepStrictEqual(Buffer.from(await res.arrayBuffer()), PNG);
    });
});

test('view: an SVG is image/svg+xml under the same sandbox, its script inert', async () => {
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('www/logo.svg')}`);
        assert.strictEqual(res.status, 200);
        assert.strictEqual(res.headers.get('content-type'), 'image/svg+xml');
        assert.match(res.headers.get('content-security-policy'), /\bsandbox\b/);
        assert.strictEqual(await res.text(), SVG);
    });
});

test('view: the extension is matched without regard to case', async () => {
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('www/Snapshot.JPG')}`);
        assert.strictEqual(res.status, 200);
        assert.strictEqual(res.headers.get('content-type'), 'image/jpeg');
        await res.arrayBuffer();
    });
});

test('view: anything but an image is a 415, before anything is opened', async () => {
    await withServer({}, async (url) => {
        for (const p of ['www/notes.txt', 'configuration.yaml', 'www', 'png', '.png.txt']) {
            const res = await fetch(`${url}/view?path=${q(p)}`);
            assert.strictEqual(res.status, 415, p);
            assert.strictEqual(res.headers.get('content-disposition'), null, p);
            assert.deepStrictEqual(await res.json(), { error: 'Not an image the preview can show' }, p);
        }
        // A repeated path is an array, which is no name at all.
        const res = await fetch(`${url}/view?path=a.png&path=b.png`);
        assert.strictEqual(res.status, 415);
        await res.arrayBuffer();
    });
});

test('view: protected images need protected=1; .git and escapes never show', async () => {
    await withServer({}, async (url) => {
        let res = await fetch(`${url}/view?path=${q('.storage/cam.png')}`);
        assert.strictEqual(res.status, 403);
        await res.arrayBuffer();
        res = await fetch(`${url}/view?path=${q('.storage/cam.png')}&protected=1`);
        assert.strictEqual(res.status, 200);
        assert.deepStrictEqual(Buffer.from(await res.arrayBuffer()), PNG);

        for (const p of ['.git/x.png', '../data/x.png', 'missing.png']) {
            res = await fetch(`${url}/view?path=${q(p)}&protected=1`);
            assert.strictEqual(res.status, 404, p);
            await res.arrayBuffer();
        }
    });
});

test('view: an image over the limit is a 413 and its descriptor is closed', async () => {
    const file = write('www/huge.png', '');
    fs.truncateSync(file, MAX_VIEW_BYTES + 1);   // sparse: costs no disk
    const { ino } = fs.statSync(file);
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('www/huge.png')}`);
        assert.strictEqual(res.status, 413);
        assert.match((await res.json()).error, /Too large to preview .*Download it instead/);
    });
    assert.strictEqual(openFds(ino), 0);
    // One byte under is shown.
    fs.truncateSync(file, MAX_VIEW_BYTES);
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('www/huge.png')}`, { method: 'HEAD' });
        assert.strictEqual(res.status, 200);
        assert.strictEqual(res.headers.get('content-length'), String(MAX_VIEW_BYTES));
    });
    fs.unlinkSync(file);
});

test('view: a cross-site request is refused, like a download', async () => {
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('www/cam.png')}`, { headers: { 'Sec-Fetch-Site': 'cross-site' } });
        assert.strictEqual(res.status, 403);
        assert.strictEqual(res.headers.get('content-type').startsWith('application/json'), true);
        await res.arrayBuffer();
    });
});

test('view: an unexpected error is a 500 JSON, not a thrown exception', async () => {
    const escapes = [];
    const broken = { openForDownload: async () => { throw new TypeError('bug'); } };
    await withServer({ downloads: broken, escapes }, async (url) => {
        const res = await fetch(`${url}/view?path=a.png`);
        assert.strictEqual(res.status, 500);
        assert.deepStrictEqual(await res.json(), { error: 'Internal error' });
    });
    assert.deepStrictEqual(escapes, []);
});

test('imageType: by extension only, case-insensitive', () => {
    assert.strictEqual(imageType('/config/www/a.PNG'), 'image/png');
    assert.strictEqual(imageType('a.jpeg'), 'image/jpeg');
    assert.strictEqual(imageType('a.svg'), 'image/svg+xml');
    for (const name of ['a.heic', 'a.tiff', 'a.txt', 'png', 'a.png/', '', 'a.png.txt']) {
        assert.strictEqual(imageType(name), null, name);
    }
});

test('the browser helpers match the server: same extensions, same limit', () => {
    assert.deepStrictEqual([...helpers.IMAGE_EXTENSIONS].sort(), Object.keys(IMAGE_TYPES).sort());
    assert.strictEqual(helpers.MAX_VIEW_BYTES, MAX_VIEW_BYTES);
    for (const name of ['a.PNG', 'b.svg', 'c.txt', 'd', 'e.png.bak', '.jpg']) {
        assert.strictEqual(helpers.isImagePath(name), imageType(name) !== null, name);
    }
});

test('viewUrl: relative and encoded; protected=1 only when on', () => {
    assert.strictEqual(helpers.viewUrl('/config/www/a b&c.png'), 'api/files/view?path=%2Fconfig%2Fwww%2Fa%20b%26c.png');
    assert.strictEqual(helpers.viewUrl('/config/.storage/a.png', { protectedOn: true }),
        'api/files/view?path=%2Fconfig%2F.storage%2Fa.png&protected=1');
    assert.strictEqual(helpers.viewUrl('plot.png', { base: 'api/scratchpad/abc' }), 'api/scratchpad/abc/view?path=plot.png');
});
