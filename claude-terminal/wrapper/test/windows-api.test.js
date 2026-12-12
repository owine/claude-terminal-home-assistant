'use strict';

// The window bar's API (windows-api.js), against a fake tmux and a fixture
// /proc. The browser side is covered by the integration test.

const { test } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const http = require('node:http');
const express = require('express');
const {
    createWindows, createWindowsRouter, claudeBusy, conversationName, windowLabel, parseWindows,
    processTrees, availableMemoryMB, NEW_WINDOW_COMMAND
} = require('../windows-api.js');

// --- fixtures ---

function procFixture({ processes = [], memAvailableKB = 4 * 1024 * 1024 } = {}) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'windows-proc-'));
    for (const p of processes) {
        fs.mkdirSync(path.join(dir, String(p.pid)));
        fs.writeFileSync(path.join(dir, String(p.pid), 'status'),
            `Name:\t${p.name}\nPid:\t${p.pid}\nPPid:\t${p.ppid}\nVmRSS:\t${p.rssKB || 0} kB\n`);
        if (p.cmdline) fs.writeFileSync(path.join(dir, String(p.pid), 'cmdline'), p.cmdline.join('\0') + '\0');
    }
    if (memAvailableKB !== null) {
        fs.writeFileSync(path.join(dir, 'meminfo'), `MemTotal: 8000000 kB\nMemAvailable: ${memAvailableKB} kB\n`);
    }
    return dir;
}

const line = (w) => [w.id, w.index, w.name, w.active ? 1 : 0, w.named ? 0 : 1, w.pid, w.command, w.title || ''].join('\t');

// A tmux with windows in one session; records every call
function fakeTmux({ windows = [], screens = {}, running = true } = {}) {
    const calls = [];
    let next = 10;
    const tmux = async (args) => {
        calls.push(args);
        if (!running) return { ok: false, stdout: '', stderr: "can't find session: claude" };
        const [cmd] = args;
        if (cmd === 'list-windows') {
            const fmt = args[args.indexOf('-F') + 1];
            const out = fmt === '#{window_id}' ? windows.map((w) => w.id) : windows.map(line);
            return { ok: true, stdout: out.join('\n') + (out.length ? '\n' : ''), stderr: '' };
        }
        if (cmd === 'capture-pane') return { ok: true, stdout: screens[args[args.indexOf('-t') + 1]] || '', stderr: '' };
        if (cmd === 'select-window') {
            const id = args[args.indexOf('-t') + 1];
            for (const w of windows) w.active = w.id === id;
            return { ok: true, stdout: '', stderr: '' };
        }
        if (cmd === 'kill-window') {
            const id = args[args.indexOf('-t') + 1];
            windows.splice(windows.findIndex((w) => w.id === id), 1);
            return { ok: true, stdout: '', stderr: '' };
        }
        if (cmd === 'new-window') {
            for (const w of windows) w.active = false;
            windows.push({ id: `@${next}`, index: windows.length + 1, name: 'bash', active: true, pid: 9000 + next, command: 'bash' });
            next++;
            return { ok: true, stdout: '', stderr: '' };
        }
        return { ok: false, stdout: '', stderr: `unknown ${cmd}` };
    };
    return { tmux, calls, windows };
}

const FOOTER_IDLE = ['> ', '─'.repeat(40), '  ? for shortcuts'].join('\n');
const FOOTER_BUSY = ['✻ Thinking…', '> ', '─'.repeat(40), '  esc to interrupt'].join('\n');

// --- pure helpers ---

test('claudeBusy reads only the footer below the input box', () => {
    assert.strictEqual(claudeBusy(FOOTER_BUSY), true);
    assert.strictEqual(claudeBusy(FOOTER_IDLE), false);
    // Quoted in the conversation, above the box: not busy
    assert.strictEqual(claudeBusy(['press esc to interrupt it', '> ', '─'.repeat(40), '  ? for shortcuts'].join('\n')), false);
    // Background shells still running
    assert.strictEqual(claudeBusy(['> ', '─'.repeat(40), '  1 shell · ↓ to manage'].join('\n')), true);
    assert.strictEqual(claudeBusy(''), false);
});

test('conversationName strips the status mark and ignores the default title', () => {
    assert.strictEqual(conversationName('✳ Fix the kitchen lights'), 'Fix the kitchen lights');
    assert.strictEqual(conversationName('⠂ Überprüfe die Küche'), 'Überprüfe die Küche');
    assert.strictEqual(conversationName('✳ Claude Code'), null);
    assert.strictEqual(conversationName('✳'), null);
    assert.strictEqual(conversationName(''), null);
    // tmux's default title is the host name: not a conversation
    assert.strictEqual(conversationName('cf20bb75dfe5'), null);
    assert.strictEqual(conversationName('Claude Code'), null);
    assert.strictEqual(conversationName('✳ ' + 'x'.repeat(200)).length, 80);
});

test('windowLabel: hand-set name, then Claude, then picker, then command', () => {
    const tree = (o) => ({ claude: false, picker: false, ...o });
    assert.strictEqual(windowLabel({ name: 'lights', named: true, command: 'bash' }, tree({ claude: true })), 'lights');
    // tmux's own names are not hand-set, even when they differ from the
    // command: copy mode's [tmux], or a rename tmux has not caught up on
    assert.strictEqual(windowLabel({ name: '[tmux]', command: 'bash', title: '✳ Fix it' }, tree({ claude: true })), 'Fix it');
    assert.strictEqual(windowLabel({ name: 'bash', command: 'htop' }, tree()), 'htop');
    assert.strictEqual(windowLabel({ name: 'bash', command: 'bash', title: '✳ Fix it' }, tree({ claude: true })), 'Fix it');
    assert.strictEqual(windowLabel({ name: 'bash', command: 'bash', title: 'Claude Code' }, tree({ claude: true })), 'claude');
    assert.strictEqual(windowLabel({ name: 'bash', command: 'bash' }, tree({ picker: true })), 'picker');
    assert.strictEqual(windowLabel({ name: 'htop', command: 'htop' }, tree()), 'htop');
});

test('parseWindows keeps tabs in the title and drops lines without a window id', () => {
    const out = '@1\t1\tbash\t1\t1\t100\tbash\t✳ a\tb\nnot-a-window\n@2\t2\tnotes\t0\t0\t200\tvim\t\n';
    const windows = parseWindows(out);
    assert.strictEqual(windows.length, 2);
    assert.deepStrictEqual(windows[0], { id: '@1', index: 1, name: 'bash', active: true, named: false, pid: 100, command: 'bash', title: '✳ a b' });
    assert.deepStrictEqual([windows[1].active, windows[1].named], [false, true]);
});

test('processTrees finds Claude (by name, version or argv), the picker, and adds up memory', async () => {
    const proc = procFixture({ processes: [
        { pid: 100, ppid: 1, name: 'bash', rssKB: 4096 },
        { pid: 101, ppid: 100, name: 'claude', rssKB: 400 * 1024 },
        { pid: 102, ppid: 101, name: 'node', rssKB: 50 * 1024 },
        { pid: 200, ppid: 1, name: 'bash', rssKB: 4096 },
        { pid: 201, ppid: 200, name: 'claude-session-', rssKB: 2048 },
        { pid: 300, ppid: 1, name: 'bash', rssKB: 4096 },
        { pid: 301, ppid: 300, name: '2.1.327', rssKB: 1024 },
        { pid: 400, ppid: 1, name: 'bash', rssKB: 4096 },
        { pid: 401, ppid: 400, name: 'node', cmdline: ['node', '/usr/lib/node_modules/.bin/claude'] },
        { pid: 500, ppid: 1, name: 'bash', rssKB: 4096 },
        { pid: 501, ppid: 500, name: 'node', cmdline: ['node', 'server.js'] }
    ] });
    const trees = await processTrees([100, 200, 300, 400, 500, 999], proc);
    assert.deepStrictEqual(trees[100], { memoryMB: 454, claude: true, picker: false });
    assert.strictEqual(trees[200].picker, true);
    assert.strictEqual(trees[300].claude, true);
    assert.strictEqual(trees[400].claude, true);
    assert.strictEqual(trees[500].claude, false);
    assert.strictEqual(trees[999].memoryMB, 0);
});

test('processTrees fails open without /proc', async () => {
    const trees = await processTrees([100], '/nonexistent-proc');
    assert.deepStrictEqual(trees[100], { memoryMB: null, claude: false, picker: false });
});

test('availableMemoryMB reads MemAvailable, null when missing', async () => {
    assert.strictEqual(await availableMemoryMB(procFixture({ memAvailableKB: 2048 * 1024 })), 2048);
    assert.strictEqual(await availableMemoryMB(procFixture({ memAvailableKB: null })), null);
});

// --- createWindows ---

function twoWindows() {
    return [
        { id: '@1', index: 1, name: 'bash', active: true, pid: 100, command: 'bash', title: '✳ Fix the lights' },
        { id: '@2', index: 2, name: 'bash', active: false, pid: 200, command: 'bash' }
    ];
}
const twoProc = () => procFixture({ processes: [
    { pid: 100, ppid: 1, name: 'bash', rssKB: 1024 },
    { pid: 101, ppid: 100, name: 'claude', rssKB: 450 * 1024 },
    { pid: 200, ppid: 1, name: 'bash', rssKB: 1024 }
] });

test('list labels the windows, marks busy ones and reports memory', async () => {
    const fake = fakeTmux({ windows: twoWindows(), screens: { '@1': FOOTER_BUSY } });
    const state = await createWindows({ tmux: fake.tmux, procDir: twoProc() }).list();
    assert.deepStrictEqual(state.windows.map((w) => [w.id, w.label, w.active, w.claude, w.busy]), [
        ['@1', 'Fix the lights', true, true, true],
        ['@2', 'bash', false, false, false]
    ]);
    assert.strictEqual(state.windows[0].memoryMB, 451);
    assert.deepStrictEqual(state.memory, { availableMB: 4096, claudeMB: 500, low: false });
});

test('a shell running something else is busy; the picker is not', async () => {
    const windows = [
        { id: '@1', index: 1, name: 'sleep', active: true, pid: 100, command: 'sleep' },
        { id: '@2', index: 2, name: 'bash', active: false, pid: 200, command: 'claude-session-' }
    ];
    const proc = procFixture({ processes: [
        { pid: 200, ppid: 1, name: 'bash' }, { pid: 201, ppid: 200, name: 'claude-session-' }
    ] });
    const state = await createWindows({ tmux: fakeTmux({ windows }).tmux, procDir: proc }).list();
    assert.deepStrictEqual(state.windows.map((w) => [w.label, w.busy]), [['sleep', true], ['picker', false]]);
});

test('low memory is flagged under 1 GB', async () => {
    const state = await createWindows({
        tmux: fakeTmux({ windows: twoWindows() }).tmux,
        procDir: procFixture({ memAvailableKB: 600 * 1024 })
    }).list();
    assert.strictEqual(state.memory.low, true);
});

test('no session: 503', async () => {
    await assert.rejects(createWindows({ tmux: fakeTmux({ running: false }).tmux, procDir: twoProc() }).list(),
        (err) => err.status === 503);
});

test('open runs the launch command in the session\'s folder, through the pane\'s shell', async () => {
    const fake = fakeTmux({ windows: twoWindows() });
    const state = await createWindows({ tmux: fake.tmux, procDir: twoProc() }).open();
    const call = fake.calls.find((c) => c[0] === 'new-window');
    assert.deepStrictEqual(call, ['new-window', '-t', '=claude:', '-c', '#{session_path}', NEW_WINDOW_COMMAND]);
    assert.match(NEW_WINDOW_COMMAND, /"\$\{CTP_LAUNCH_COMMAND:-:\}; exec bash -l"/);
    assert.strictEqual(state.windows.length, 3);
});

test('select switches only to a window of this session', async () => {
    const fake = fakeTmux({ windows: twoWindows() });
    const windows = createWindows({ tmux: fake.tmux, procDir: twoProc() });
    const state = await windows.select('@2');
    assert.strictEqual(state.windows.find((w) => w.active).id, '@2');
    await assert.rejects(windows.select('@9'), (err) => err.status === 404);
    await assert.rejects(windows.select('1; kill-server'), (err) => err.status === 400);
    await assert.rejects(windows.select('claude:1'), (err) => err.status === 400);
    assert.ok(!fake.calls.some((c) => c[0] === 'select-window' && c.includes('@9')));
});

test('close ends a window, but never the last one', async () => {
    const fake = fakeTmux({ windows: twoWindows() });
    const windows = createWindows({ tmux: fake.tmux, procDir: twoProc() });
    const state = await windows.close('@2');
    assert.deepStrictEqual(state.windows.map((w) => w.id), ['@1']);
    await assert.rejects(windows.close('@1'), (err) => err.status === 409);
    await assert.rejects(windows.close('@2'), (err) => err.status === 404);
});

test('two closes at once cannot both pass the last-window check', async () => {
    const fake = fakeTmux({ windows: twoWindows() });
    const windows = createWindows({ tmux: fake.tmux, procDir: twoProc() });
    const results = await Promise.allSettled([windows.close('@1'), windows.close('@2')]);
    assert.deepStrictEqual(results.map((r) => r.status).sort(), ['fulfilled', 'rejected']);
    assert.strictEqual(fake.windows.length, 1);
    assert.strictEqual(results.find((r) => r.status === 'rejected').reason.status, 409);
});

// --- router ---

async function serve(windows) {
    const app = express();
    const pass = (req, res, next) => next();
    const errors = [];
    app.use('/api/windows', createWindowsRouter({
        windows,
        limiter: pass,
        guard: (req, res, next) => (req.get('x-refuse') ? res.status(403).json({ error: 'refused' }) : next()),
        log: (...a) => errors.push(a)
    }));
    const server = http.createServer(app);
    await new Promise((r) => server.listen(0, '127.0.0.1', r));
    const base = `http://127.0.0.1:${server.address().port}/api/windows`;
    return { base, errors, close: () => new Promise((r) => server.close(r)) };
}

test('router: answers with the state, maps errors to their status, never caches', async () => {
    const fake = fakeTmux({ windows: twoWindows() });
    const srv = await serve(createWindows({ tmux: fake.tmux, procDir: twoProc() }));
    try {
        let res = await fetch(srv.base);
        assert.strictEqual(res.status, 200);
        assert.strictEqual(res.headers.get('cache-control'), 'no-store');
        assert.strictEqual((await res.json()).windows.length, 2);

        res = await fetch(`${srv.base}/@2/select`, { method: 'POST' });
        assert.strictEqual(res.status, 200);

        res = await fetch(`${srv.base}/@2/close`, { method: 'POST' });
        assert.strictEqual(res.status, 200);
        res = await fetch(`${srv.base}/@1/close`, { method: 'POST' });
        assert.strictEqual(res.status, 409);
        assert.match((await res.json()).error, /last window/);

        res = await fetch(`${srv.base}/nope/select`, { method: 'POST' });
        assert.strictEqual(res.status, 400);
    } finally {
        await srv.close();
    }
});

test('router: the guard stands in front of every POST, not the GET', async () => {
    const fake = fakeTmux({ windows: twoWindows() });
    const srv = await serve(createWindows({ tmux: fake.tmux, procDir: twoProc() }));
    try {
        const refuse = { 'x-refuse': '1' };
        assert.strictEqual((await fetch(srv.base, { headers: refuse })).status, 200);
        for (const p of ['', '/@1/select', '/@2/close']) {
            assert.strictEqual((await fetch(srv.base + p, { method: 'POST', headers: refuse })).status, 403, p);
        }
        assert.ok(!fake.calls.some((c) => ['new-window', 'select-window', 'kill-window'].includes(c[0])));
    } finally {
        await srv.close();
    }
});

test('router: by default a same-site page cannot change the windows', async () => {
    const fake = fakeTmux({ windows: twoWindows() });
    const app = express();
    app.use('/api/windows', createWindowsRouter({
        windows: createWindows({ tmux: fake.tmux, procDir: twoProc() }),
        limiter: (req, res, next) => next(),
        log: () => {}
    }));
    const server = http.createServer(app);
    await new Promise((r) => server.listen(0, '127.0.0.1', r));
    const base = `http://127.0.0.1:${server.address().port}/api/windows`;
    try {
        for (const site of ['same-site', 'cross-site']) {
            const res = await fetch(`${base}/@1/close`, { method: 'POST', headers: { 'sec-fetch-site': site } });
            assert.strictEqual(res.status, 403, site);
        }
        assert.ok(!fake.calls.some((c) => c[0] === 'kill-window'));
        const res = await fetch(`${base}/@2/close`, { method: 'POST', headers: { 'sec-fetch-site': 'same-origin' } });
        assert.strictEqual(res.status, 200);
    } finally {
        await new Promise((r) => server.close(r));
    }
});

test('router: an unexpected error is a 500 with no detail, and is logged', async () => {
    const srv = await serve({ list: async () => { throw new Error('boom /secret/path'); } });
    try {
        const res = await fetch(srv.base);
        assert.strictEqual(res.status, 500);
        assert.doesNotMatch(JSON.stringify(await res.json()), /secret/);
        assert.strictEqual(srv.errors.length, 1);
    } finally {
        await srv.close();
    }
});
