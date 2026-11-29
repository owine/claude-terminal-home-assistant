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
const {
    imageType, viewType, parseRange, IMAGE_TYPES, AUDIO_TYPES, VIDEO_TYPES, MAX_VIEW_BYTES,
} = require('../files-download.js');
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
const SOUND = Buffer.from(Array.from({ length: 1000 }, (_, i) => i % 256));
write('tts/hello.mp3', SOUND);
write('clips/door.mp4', SOUND);
write('clips/empty.webm', '');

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
            assert.deepStrictEqual(await res.json(), { error: 'Not a file the preview can show' }, p);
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
    assert.deepStrictEqual([...helpers.AUDIO_EXTENSIONS].sort(), Object.keys(AUDIO_TYPES).sort());
    assert.deepStrictEqual([...helpers.VIDEO_EXTENSIONS].sort(), Object.keys(VIDEO_TYPES).sort());
    for (const ext of Object.keys(AUDIO_TYPES)) assert.strictEqual(helpers.previewKind('a.' + ext.toUpperCase()), 'audio', ext);
    for (const ext of Object.keys(VIDEO_TYPES)) assert.strictEqual(helpers.previewKind('a.' + ext), 'video', ext);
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

// --- audio and video: byte ranges ---

test('view: audio and video are served inline with their type and Accept-Ranges', async () => {
    await withServer({}, async (url) => {
        for (const [p, type] of [['tts/hello.mp3', 'audio/mpeg'], ['clips/door.mp4', 'video/mp4']]) {
            const res = await fetch(`${url}/view?path=${q(p)}`);
            assert.strictEqual(res.status, 200, p);
            assert.strictEqual(res.headers.get('content-type'), type, p);
            assert.strictEqual(res.headers.get('accept-ranges'), 'bytes', p);
            assert.strictEqual(res.headers.get('content-disposition'), 'inline', p);
            assert.match(res.headers.get('content-security-policy'), /\bsandbox\b/, p);
            assert.deepStrictEqual(Buffer.from(await res.arrayBuffer()), SOUND, p);
        }
    });
});

test('view: a Range request gets a 206 with exactly those bytes', async () => {
    await withServer({}, async (url) => {
        const cases = [
            ['bytes=0-1', 0, 1],          // Safari's first probe
            ['bytes=100-199', 100, 199],
            ['bytes=990-', 990, 999],
            ['bytes=-10', 990, 999],      // the last 10
            ['bytes=995-5000', 995, 999], // an end past the file is clamped
        ];
        for (const [range, start, end] of cases) {
            const res = await fetch(`${url}/view?path=${q('tts/hello.mp3')}`, { headers: { Range: range } });
            assert.strictEqual(res.status, 206, range);
            assert.strictEqual(res.headers.get('content-range'), `bytes ${start}-${end}/1000`, range);
            assert.strictEqual(res.headers.get('content-length'), String(end - start + 1), range);
            assert.deepStrictEqual(Buffer.from(await res.arrayBuffer()), SOUND.subarray(start, end + 1), range);
        }
    });
});

test('view: a range past the end is a 416 naming the size; odd ranges get the whole file', async () => {
    await withServer({}, async (url) => {
        let res = await fetch(`${url}/view?path=${q('tts/hello.mp3')}`, { headers: { Range: 'bytes=1000-' } });
        assert.strictEqual(res.status, 416);
        assert.strictEqual(res.headers.get('content-range'), 'bytes */1000');
        assert.strictEqual(res.headers.get('content-type').startsWith('application/json'), true);
        await res.arrayBuffer();
        res = await fetch(`${url}/view?path=${q('clips/empty.webm')}`, { headers: { Range: 'bytes=0-' } });
        assert.strictEqual(res.status, 416);
        await res.arrayBuffer();

        for (const range of ['bytes=0-1,5-6', 'bytes=5-2', 'items=0-1', 'bytes=-', 'bytes=a-b']) {
            res = await fetch(`${url}/view?path=${q('tts/hello.mp3')}`, { headers: { Range: range } });
            assert.strictEqual(res.status, 200, range);
            assert.strictEqual(res.headers.get('content-range'), null, range);
            assert.strictEqual((await res.arrayBuffer()).byteLength, 1000, range);
        }
        // If-Range cannot be checked, so the whole file it is.
        res = await fetch(`${url}/view?path=${q('tts/hello.mp3')}`, { headers: { Range: 'bytes=0-1', 'If-Range': '"x"' } });
        assert.strictEqual(res.status, 200);
        assert.strictEqual((await res.arrayBuffer()).byteLength, 1000);
    });
});

test('view: a 416 closes the file', async () => {
    const { ino } = fs.statSync(write('tts/probe.mp3', SOUND));
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('tts/probe.mp3')}`, { headers: { Range: 'bytes=5000-' } });
        assert.strictEqual(res.status, 416);
        await res.arrayBuffer();
    });
    assert.strictEqual(openFds(ino), 0);
});

test('view: media has no size cap; only images do', async () => {
    const file = write('clips/long.mp4', '');
    fs.truncateSync(file, MAX_VIEW_BYTES + 1);
    await withServer({}, async (url) => {
        const res = await fetch(`${url}/view?path=${q('clips/long.mp4')}`, { headers: { Range: 'bytes=0-1' } });
        assert.strictEqual(res.status, 206);
        assert.strictEqual(res.headers.get('content-range'), `bytes 0-1/${MAX_VIEW_BYTES + 1}`);
        await res.arrayBuffer();
    });
    fs.unlinkSync(file);
});

test('view: a paused player (a stalled read) is cut off quietly', async () => {
    const file = write('clips/big.webm', Buffer.alloc(8 * 1024 * 1024, 1));
    const logged = [];
    const { createDownloads } = require('../files-download.js');
    const { api } = require('./files-download-fixture.js');
    const downloads = createDownloads({ api, idleMs: 200 });
    await withServer({ downloads, log: (m) => logged.push(m) }, async (url) => {
        const res = await fetch(`${url}/view?path=${q('clips/big.webm')}`);
        assert.strictEqual(res.status, 200);
        const reader = res.body.getReader();
        await reader.read();   // then stop reading, as a paused <video> does
        await new Promise((r) => setTimeout(r, 600));
        // It was cut off: reading on fails before the 8 MB arrive.
        let got = 0;
        const cut = await (async () => {
            try {
                for (;;) {
                    const { done, value } = await reader.read();
                    if (done) return false;
                    got += value.length;
                }
            } catch {
                return true;
            }
        })();
        assert.strictEqual(cut, true, `read ${got} more bytes to the end`);
    });
    assert.deepStrictEqual(logged, []);
    fs.unlinkSync(file);
});

test('parseRange: single ranges only, clamped, with unsatisfiable ones named', () => {
    assert.deepStrictEqual(parseRange('bytes=0-0', 10), { start: 0, end: 0 });
    assert.deepStrictEqual(parseRange(' bytes=2-4 ', 10), { start: 2, end: 4 });
    assert.deepStrictEqual(parseRange('bytes=-100', 10), { start: 0, end: 9 });
    assert.strictEqual(parseRange('bytes=-0', 10), 'unsatisfiable');
    assert.strictEqual(parseRange('bytes=10-', 10), 'unsatisfiable');
    assert.strictEqual(parseRange('bytes=99999999999999999999-', 10), 'unsatisfiable');
    for (const h of [undefined, '', 'bytes=', 'bytes=-', 'bytes=1-2,3-4', 'bytes=4-2', 'bytes=1.5-2']) {
        assert.strictEqual(parseRange(h, 10), null, String(h));
    }
});

test('viewType: images, audio and video; nothing else', () => {
    assert.strictEqual(viewType('a.MP3'), 'audio/mpeg');
    assert.strictEqual(viewType('a.mov'), 'video/quicktime');
    assert.strictEqual(viewType('a.png'), 'image/png');
    assert.strictEqual(viewType('a.zip'), null);
    assert.strictEqual(viewType('a.mkv'), null);
});
