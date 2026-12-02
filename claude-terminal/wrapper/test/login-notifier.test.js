'use strict';

const assert = require('node:assert');
const fs = require('node:fs');
const http = require('node:http');
const os = require('node:os');
const path = require('node:path');
const {
    createLoginNotifier,
    loginNotifierFromEnv,
    notificationBody,
    NOTIFICATION_ID,
} = require('../login-notifier.js');

let passed = 0;
const tests = [];
function test(name, fn) { tests.push({ name, fn }); }

const NOW = 1_800_000_000_000;
// A complete authorize URL, as isAuthUrl requires (see login-link.test.js).
const AUTHORIZE =
    'https://claude.com/cai/oauth/authorize?code=true&client_id=abc&response_type=code' +
    '&redirect_uri=https%3A%2F%2Fplatform.claude.com%2Foauth%2Fcode%2Fcallback' +
    '&scope=user%3Ainference&code_challenge=challenge&code_challenge_method=S256';
const URL_A = `${AUTHORIZE}&state=AAAAAAAA`;
const URL_B = `${AUTHORIZE}&state=BBBBBBBB`;
const CRED_PATH = '/home/.claude/.credentials.json';

// A fake world for one notifier: a tmux pane, a credentials file and the
// Supervisor. Each piece is mutable so a test can move it between ticks.
function world() {
    const w = {
        screen: '',            // what capture-pane prints; null = no session
        width: '80',
        credentials: null,     // file contents; null = missing
        status: 200,           // Supervisor response status; 'throw' = network error
        calls: [],             // [{ service, body, headers }]
        logs: [],
        captures: 0,           // capture-pane calls, i.e. ticks that got that far
        gate: null,            // a promise execFile waits on, to hold a tick in flight
        fetchGate: null,       // the same for fetch
    };
    w.execFile = async (file, args, opts, cb) => {
        assert.strictEqual(file, 'tmux');
        if (args[0] === 'capture-pane') w.captures++;
        if (w.gate) await w.gate;
        if (w.screen === null) return cb(new Error('no server running'));
        if (args[0] === 'capture-pane') return cb(null, w.screen);
        if (args[0] === 'display-message') return cb(null, `${w.width}\n`);
        return cb(new Error(`unexpected tmux ${args[0]}`));
    };
    w.readFile = async (p) => {
        assert.strictEqual(p, CRED_PATH);
        if (w.readError) throw Object.assign(new Error(w.readError), { code: w.readError });
        if (w.credentials === null) throw Object.assign(new Error('ENOENT'), { code: 'ENOENT' });
        return w.credentials;
    };
    w.fetch = async (url, init) => {
        const service = url.split('/').pop();
        w.calls.push({ url, service, body: JSON.parse(init.body), headers: init.headers });
        if (w.fetchGate) await w.fetchGate;
        if (w.status === 'throw') throw new Error('connect ECONNREFUSED');
        return { ok: w.status >= 200 && w.status < 300, status: w.status };
    };
    w.notifier = (opts = {}) => createLoginNotifier({
        supervisorToken: 'SUPTOKEN',
        homeDir: '/home',
        execFile: w.execFile,
        readFile: w.readFile,
        fetch: w.fetch,
        now: () => NOW,
        log: { log: (m) => w.logs.push(m) },
        ...opts,
    });
    // A different token is a different saved login: a new login, an account
    // switch or a refresh.
    w.loggedIn = (expiresAt = NOW + 3600_000, accessToken = 'x') => {
        w.credentials = JSON.stringify({ claudeAiOauth: { accessToken, expiresAt } });
    };
    w.loginScreen = (url) => {
        w.screen = ['Browser didn\'t open? Use the url below to sign in:', '', url, '', 'Paste code here if prompted > '].join('\n');
    };
    w.services = () => w.calls.map((c) => c.service);
    return w;
}

// --- posting ---

test('posts the login URL found on the pane', async () => {
    const w = world();
    w.loginScreen(URL_A);
    await w.notifier().tick();
    assert.deepStrictEqual(w.services(), ['create']);
    const call = w.calls[0];
    assert.strictEqual(call.url, 'http://supervisor/core/api/services/persistent_notification/create');
    assert.strictEqual(call.headers.Authorization, 'Bearer SUPTOKEN');
    assert.strictEqual(call.body.notification_id, NOTIFICATION_ID);
    assert.ok(call.body.message.includes(`](${URL_A})`), 'markdown link');
    assert.ok(call.body.message.includes(`\`${URL_A}\``), 'plain-text fallback');
    assert.match(call.body.message, /paste the code/i);
});

test('rebuilds a URL Ink hard-wrapped across rows, using the pane width', async () => {
    const w = world();
    w.width = '40';
    const rows = URL_A.match(/.{1,40}/g);
    w.screen = ['Sign in:', ...rows, '', 'Paste code here if prompted >'].join('\n');
    await w.notifier().tick();
    assert.strictEqual(w.calls.length, 1);
    assert.ok(w.calls[0].body.message.includes(URL_A));
});

test('posts the short sign-in link Claude Code 2.1.334 prints', async () => {
    // client_id, scope and code_challenge packed into the first query
    // component; see login-link.test.js.
    const short = 'https://claude.ai/oauth/authorize?_8E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';
    const w = world();
    w.loginScreen(short);
    await w.notifier().tick();
    assert.deepStrictEqual(w.services(), ['create']);
    assert.ok(w.calls[0].body.message.includes(`](${short})`));
});

test('posts nothing for a login URL cut short on the pane', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A.slice(0, URL_A.indexOf('&code_challenge=')));
    await n.tick();
    w.loginScreen(`${URL_A.slice(0, 80)}…`);
    await n.tick();
    assert.deepStrictEqual(w.calls, []);
    w.loginScreen(URL_A);
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('posts nothing when the pane has no auth URL', async () => {
    const w = world();
    w.screen = 'https://claude.ai/code/session_123 is a Remote Control link\n$ ';
    await w.notifier().tick();
    assert.deepStrictEqual(w.calls, []);
});

// --- /login while still logged in (renewing, or switching account) ---
//
// The old login stays valid until the new one is saved, so "logged in" can
// neither suppress the link nor dismiss it. Ported from ESJavadex/claude-code-ha
// 2c4ad18 (Neil Sleightholm).

test('a logged-in user running /login gets the link posted', async () => {
    const w = world();
    w.loggedIn();
    w.loginScreen(URL_A);
    await w.notifier().tick();
    assert.deepStrictEqual(w.services(), ['create']);
    assert.ok(w.calls[0].body.message.includes(URL_A));
});

test('/login while logged in: the link stays up while the saved login is unchanged', async () => {
    const w = world();
    w.loggedIn();
    w.loginScreen(URL_A);
    const n = w.notifier();
    for (let i = 0; i < 5; i++) await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('/login while logged in: dismissed once the new login is saved', async () => {
    const w = world();
    w.loggedIn();
    w.loginScreen(URL_A);
    const n = w.notifier();
    await n.tick();
    w.loggedIn(NOW + 7200_000, 'y'); // new login written, link still on screen
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
    assert.ok(w.logs.some((m) => /login complete/.test(m)));
    w.loggedIn(NOW - 1, 'y');        // later expiry must not bring the used link back
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

test('/login while logged in: a credentials read that fails does not later pass for a new login', async () => {
    const w = world();
    w.loggedIn();
    const n = w.notifier();
    await n.tick();                 // stamp of the saved login seen once
    w.readError = 'EACCES';         // unreadable just as the link is posted
    w.loginScreen(URL_A);
    await n.tick();
    w.readError = null;             // readable again, unchanged
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create'], 'still up: nothing new was saved');
    w.loggedIn(NOW + 7200_000, 'y');
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

test('/login while logged in: unreadable on the very first read, the next good read is the baseline', async () => {
    const w = world();
    w.loggedIn();
    w.readError = 'EACCES';         // no stamp has ever been read
    w.loginScreen(URL_A);
    const n = w.notifier();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
    w.readError = null;             // readable, the same login as before
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create'], 'taken as the baseline, not as a new login');
    w.loggedIn(NOW + 7200_000, 'y');
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

test('/login while logged in: a half-written credentials file does not later pass for a new login', async () => {
    const w = world();
    w.loggedIn();
    const saved = w.credentials;
    const n = w.notifier();
    await n.tick();
    w.credentials = saved.slice(0, 10); // caught mid-write as the link is posted
    w.loginScreen(URL_A);
    await n.tick();
    w.credentials = saved;
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('a changed but logged-out credentials file does not dismiss', async () => {
    const w = world();
    w.loggedIn();
    w.loginScreen(URL_A);
    const n = w.notifier();
    await n.tick();
    w.loggedIn(NOW - 1, 'y');        // rewritten, but expired
    await n.tick();
    w.credentials = null;            // or removed (/logout)
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('/login while logged in, then cancelled: dismissed once the screen is gone', async () => {
    const w = world();
    w.loggedIn();
    w.loginScreen(URL_A);
    const n = w.notifier();
    await n.tick();
    w.screen = '> '; // Esc back to the prompt; nothing saved
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
    assert.ok(w.logs.some((m) => /login screen gone/.test(m)));
});

test('/login while logged in, left and come back to unchanged: posted again', async () => {
    const w = world();
    w.loggedIn();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = 'root@ha:/config# '; // another window
    await n.tick();
    await n.tick();
    w.loginScreen(URL_A);
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss', 'create']);
});

test('/login while logged in, left, then the new login saved: never re-posted', async () => {
    const w = world();
    w.loggedIn();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = 'root@ha:/config# '; // another window
    await n.tick();
    await n.tick();
    w.loginScreen(URL_A);            // back, code pasted before the next poll
    w.loggedIn(NOW + 7200_000, 'y');
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

test('the same URL is posted once, not every poll', async () => {
    const w = world();
    w.loginScreen(URL_A);
    const n = w.notifier();
    await n.tick();
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('a new login (new URL) is posted again', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.loginScreen(URL_B);
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'create']);
    assert.ok(w.calls[1].body.message.includes(URL_B));
});

// --- dismissal ---

test('dismisses once the login succeeds', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.loggedIn();
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
    assert.deepStrictEqual(w.calls[1].body, { notification_id: NOTIFICATION_ID });
});

test('a used URL is not re-posted when the access token later expires', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.loggedIn();
    await n.tick();
    w.loggedIn(NOW - 1); // expired, URL still on screen
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

test('a failed dismiss is retried on the next poll', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.loggedIn();
    w.status = 500;
    await n.tick();
    w.status = 200;
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss', 'dismiss']);
});

test('a failed create is retried on the next poll', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    w.status = 'throw';
    await n.tick();
    w.status = 200;
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'create']);
});

// A Console (API-billing) login stores an API key in ~/.claude.json and never
// writes claudeAiOauth, so the credentials check never sees it finish. The
// login screen going away is what ends it.
test('Console login: dismissed once the URL has left the pane for two polls', async () => {
    const w = world();
    w.credentials = '{}';
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = 'Login successful. Press Enter to continue\n> ';
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create'], 'not after one poll');
    await n.tick();
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
    assert.ok(w.logs.some((m) => /login screen gone/.test(m)));
});

test('aborted login (claude exited to a shell): dismissed after two polls', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = 'root@ha:/config# ';
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

// The capture sees the active window of the session only. Switching to
// another tmux window for a few seconds takes the URL off the capture while
// the login still waits for its code. It was dismissed for good: a URL once
// posted was never posted again.
test('a login screen that leaves the capture and comes back is posted again', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = 'root@ha:/config# '; // another window
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
    w.loginScreen(URL_A);
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss', 'create']);
    assert.ok(w.calls[2].body.message.includes(URL_A));
});

test('a link dismissed because the login completed is still never re-posted', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.loggedIn();
    await n.tick();
    w.screen = '';
    await n.tick();
    w.loggedIn(NOW - 1);
    w.loginScreen(URL_A);
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

// A link forgotten as gone can still be the one that logs the user in: they
// switch back to the login window and paste the code before the next poll
// sees the link again. The next poll finds them logged in - so that link is
// used, and must not come back once the token expires with it still on
// screen.
test('a link forgotten as gone, then used to log in, is never re-posted', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = 'root@ha:/config# '; // another window
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
    w.loginScreen(URL_A);           // back, code pasted before the next poll
    w.loggedIn();
    await n.tick();
    w.loggedIn(NOW - 1);            // hours later: expired, link still there
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

// --- truncated captures ---
//
// capture-pane and the pane-width query are two tmux calls. One that lands
// mid-resize rebuilds the URL from rows at the wrong width and stops short:
// a prefix of the real URL that still looks like an auth URL. Posted, it
// replaced the good link with a broken one, and the good one - already
// posted - was never put back. isAuthUrl now rejects most such prefixes (a
// parameter missing); one cut inside the state value still gets through.

const TRUNCATED_A = URL_A.slice(0, -3);

test('a truncated capture of the posted URL does not replace it', async () => {
    assert.ok(require('../public/login-link.js').isAuthUrl(TRUNCATED_A), 'fixture still looks like an auth URL');
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.loginScreen(TRUNCATED_A);
    await n.tick();
    w.loginScreen(URL_A);
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('a truncated capture still counts as the login screen being up', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.loginScreen(TRUNCATED_A);
    for (let i = 0; i < 4; i++) await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('captures that show only an elided or cut-off link do not dismiss it', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    // Rejected as incomplete (no state at all, then an ellipsis), so no URL
    // comes back, but the link still starts on the pane.
    w.loginScreen(AUTHORIZE);
    for (let i = 0; i < 3; i++) await n.tick();
    w.loginScreen(`${URL_A.slice(0, 60)}…`);
    for (let i = 0; i < 3; i++) await n.tick();
    assert.deepStrictEqual(w.services(), ['create'], 'still up');
    // A pane with no login link at all still ends it after two polls.
    w.screen = 'Login successful. Press Enter to continue\n> ';
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

test('another link to a Claude host does not keep a gone login link up', async () => {
    const w = world();
    w.credentials = '{}';
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = 'Login cancelled. See https://code.claude.com/docs/en/authentication\n> ';
    await n.tick();
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'dismiss']);
});

test('a cut-off link whose host a wrap splits across rows still counts as on the pane', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    // Narrow pane: the host is split, and the URL ends elided.
    const cut = `${URL_A.slice(0, 90)}…`;
    w.screen = ['Use the url below to sign in:', cut.slice(0, 14), cut.slice(14, 40), cut.slice(40), ''].join('\n');
    w.width = '200'; // rows not filled to it, so they are not joined into a URL
    for (let i = 0; i < 3; i++) await n.tick();
    assert.deepStrictEqual(w.services(), ['create'], 'still up');
});

test('a truncated URL seen first is replaced by the full one', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(TRUNCATED_A);
    await n.tick();
    w.loginScreen(URL_A);
    await n.tick();
    w.loginScreen(TRUNCATED_A);
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create', 'create']);
    assert.ok(w.calls[1].body.message.includes(`\`${URL_A}\``));
});

test('a single blank capture between good ones does not dismiss', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = '';
    await n.tick();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = '';
    await n.tick();
    w.loginScreen(URL_A);
    await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

test('failed captures do not count towards dismissal', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    await n.tick();
    w.screen = null; // tmux unreachable
    for (let i = 0; i < 5; i++) await n.tick();
    assert.deepStrictEqual(w.services(), ['create']);
});

// --- logging ---

test('a Supervisor that keeps failing logs once, then once on recovery', async () => {
    const w = world();
    const n = w.notifier();
    w.loginScreen(URL_A);
    w.status = 502;
    for (let i = 0; i < 10; i++) await n.tick();
    assert.strictEqual(w.calls.length, 10, 'still retried every poll');
    assert.strictEqual(w.logs.filter((m) => /HTTP 502/.test(m)).length, 1);
    w.status = 401;
    await n.tick();
    await n.tick();
    assert.strictEqual(w.logs.filter((m) => /HTTP 401/.test(m)).length, 1, 'a new failure is logged');
    w.status = 200;
    await n.tick();
    assert.strictEqual(w.logs.filter((m) => /working again/.test(m)).length, 1);
    assert.ok(w.logs.some((m) => /posted/.test(m)));
});

// --- polling loop ---

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

test('the loop keeps polling until stop(), then stops', async () => {
    const w = world();
    const n = w.notifier({ pollMs: 5, maxPollMs: 5 });
    await n.start();
    await sleep(60);
    n.stop();
    const seen = w.captures;
    assert.ok(seen >= 3, `polled ${seen} times`);
    await sleep(40);
    assert.strictEqual(w.captures, seen, 'no polls after stop()');
});

test('stop() during start()\'s dismiss leaves no loop behind', async () => {
    const w = world();
    let release;
    w.fetchGate = new Promise((r) => { release = r; });
    const n = w.notifier({ pollMs: 5, maxPollMs: 5 });
    const starting = n.start();
    n.stop();
    w.fetchGate = null;
    release();
    await starting;
    await sleep(40);
    assert.strictEqual(w.captures, 0);
});

test('stop() then start() during an in-flight tick runs one loop, not two', async () => {
    const w = world();
    const n = w.notifier({ pollMs: 5, maxPollMs: 5 });
    await n.start();
    let release;
    w.gate = new Promise((r) => { release = r; });
    await sleep(20);            // first loop's tick is now held in execFile
    n.stop();
    await n.start();            // second loop
    w.gate = null;
    release();                  // first loop's tick finishes
    await sleep(30);
    n.stop();                   // stops the second loop; an orphaned first would carry on
    const seen = w.captures;
    await sleep(40);
    assert.strictEqual(w.captures, seen, 'no loop survives stop()');
});

test('start() clears a stale notification before polling', async () => {
    const w = world();
    const n = w.notifier();
    await n.start();
    n.stop();
    assert.deepStrictEqual(w.services(), ['dismiss']);
});

// --- back-off ---
//
// Every poll captures the pane, logged in or not (/login prints its link
// while the old login is still valid), and each capture spawns two tmux
// processes - every 3 s, all day, on a Pi. With nothing to watch the loop
// backs off; a login link brings it back.

// Fake timers: each setTimeout replaces the one pending callback, and fire()
// runs it to completion (its tick and the next schedule).
function fakeTimers() {
    const t = { pending: null, delays: [] };
    t.setTimeout = (fn, ms) => {
        t.pending = fn;
        t.delays.push(ms);
        return { unref() {} };
    };
    t.clearTimeout = () => { t.pending = null; };
    t.fire = async () => {
        const fn = t.pending;
        assert.ok(fn, 'a poll is scheduled');
        t.pending = null;
        await fn();
    };
    return t;
}

test('with no login screen, polling backs off to a cap', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.screen = 'root@ha:/config# ';
    await n.start();
    for (let i = 0; i < 7; i++) await t.fire();
    assert.deepStrictEqual(t.delays, [3000, 6000, 12000, 24000, 30000, 30000, 30000, 30000]);
    n.stop();
});

test('logged in and idle, polling backs off the same way', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.loggedIn();
    w.screen = '> ';
    await n.start();
    for (let i = 0; i < 5; i++) await t.fire();
    assert.deepStrictEqual(t.delays, [3000, 6000, 12000, 24000, 30000, 30000]);
    assert.strictEqual(w.captures, 5, 'the pane is still watched for /login');
    n.stop();
});

test('a login link brings polling back to 3 s while its notification is up', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.screen = '';
    await n.start();
    for (let i = 0; i < 5; i++) await t.fire();
    assert.strictEqual(t.delays.at(-1), 30000);
    w.loginScreen(URL_A);
    await t.fire();
    assert.deepStrictEqual(w.services(), ['dismiss', 'create']);
    assert.strictEqual(t.delays.at(-1), 3000, 'fast again once a link is up');
    await t.fire();
    await t.fire();
    assert.strictEqual(t.delays.at(-1), 3000, 'and stays fast while it is shown');
    w.loggedIn();
    await t.fire();
    assert.deepStrictEqual(w.services(), ['dismiss', 'create', 'dismiss']);
    assert.strictEqual(t.delays.at(-1), 6000, 'backs off again once it is dismissed');
    n.stop();
});

// At boot the wrapper starts well before tmux does (packages, Docker CLI
// and ha-mcp come in between). Backing off through those failed captures
// left a fresh install's first login waiting up to 30 s for its link.
test('until the pane has been captured once, failed captures keep polling at 3 s', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.screen = null; // no tmux session yet
    await n.start();
    for (let i = 0; i < 5; i++) await t.fire();
    assert.deepStrictEqual(t.delays, [3000, 3000, 3000, 3000, 3000, 3000]);
    w.screen = 'root@ha:/config# ';
    await t.fire();
    assert.strictEqual(t.delays.at(-1), 6000, 'backs off once the pane is up and idle');
    n.stop();
});

// Later on, a session that has gone away (the shell exited) is no reason to
// poll fast forever.
test('once the pane has been seen, failed captures back off like idle ones', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.screen = '';
    await n.start();
    await t.fire();
    w.screen = null;
    await t.fire();
    await t.fire();
    assert.deepStrictEqual(t.delays, [3000, 6000, 12000, 24000]);
    n.stop();
});

test('a restart waits for the pane at 3 s again', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.screen = '';
    await n.start();
    await t.fire();             // pane seen
    n.stop();
    w.screen = null;
    await n.start();
    await t.fire();
    await t.fire();
    assert.deepStrictEqual(t.delays.slice(-3), [3000, 3000, 3000]);
    n.stop();
});

test('a restart begins at the base interval again', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    await n.start();
    for (let i = 0; i < 5; i++) await t.fire();
    n.stop();
    await n.start();
    assert.strictEqual(t.delays.at(-1), 3000);
    n.stop();
});

test('a link whose create failed keeps polling fast, to retry', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.loginScreen(URL_A);
    w.status = 503;
    await n.start();
    for (let i = 0; i < 4; i++) await t.fire();
    assert.deepStrictEqual(t.delays, [3000, 3000, 3000, 3000, 3000]);
    n.stop();
});

test('a used link left on screen does not keep polling fast', async () => {
    const w = world();
    const t = fakeTimers();
    const n = w.notifier({ timers: t });
    w.loginScreen(URL_A);
    await n.start();
    await t.fire();             // posted
    w.loggedIn();
    await t.fire();             // dismissed: login complete
    w.loggedIn(NOW - 1);        // token expires, link still on screen
    for (let i = 0; i < 3; i++) await t.fire();
    assert.deepStrictEqual(w.services(), ['dismiss', 'create', 'dismiss']);
    assert.deepStrictEqual(t.delays.slice(-3), [12000, 24000, 30000]);
    n.stop();
});

// --- logged-in detection ---

test('credentials without claudeAiOauth, or unparseable, read as logged out', async () => {
    for (const contents of ['{}', 'not json', JSON.stringify({ claudeAiOauth: {} })]) {
        const w = world();
        w.credentials = contents;
        w.loginScreen(URL_A);
        await w.notifier().tick();
        assert.deepStrictEqual(w.services(), ['create'], contents);
    }
});

// --- never throws ---

test('no tmux session yet: tick resolves quietly', async () => {
    const w = world();
    w.screen = null;
    await w.notifier().tick();
    assert.deepStrictEqual(w.calls, []);
});

test('tick never rejects, even when every dependency throws', async () => {
    const boom = () => { throw new Error('boom'); };
    const n = createLoginNotifier({
        supervisorToken: 't',
        homeDir: '/home',
        execFile: boom,
        readFile: boom,
        fetch: boom,
        now: boom,
        log: { log: () => {} },
    });
    await n.tick();
    await n.start();
    n.stop();
});

// --- Supervisor socket ---

// A real HTTP server on a Unix socket in a fresh temp dir, standing in for
// Supervisor's per-app socket (SUPERVISOR_SOCKET). Records each request.
async function socketSupervisor(status = 200) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ctp-sup-'));
    const socketPath = path.join(dir, 'supervisor.sock');
    const requests = [];
    const server = http.createServer((req, res) => {
        let body = '';
        req.on('data', (c) => { body += c; });
        req.on('end', () => {
            requests.push({ method: req.method, url: req.url, headers: req.headers, body: JSON.parse(body) });
            res.writeHead(status, { 'Content-Type': 'application/json' });
            res.end('[]');
        });
    });
    await new Promise((resolve) => server.listen(socketPath, resolve));
    return {
        socketPath,
        requests,
        close: () => new Promise((resolve) => server.close(() => {
            fs.rmSync(dir, { recursive: true, force: true });
            resolve();
        })),
    };
}

test('socket: posts over SUPERVISOR_SOCKET with no token', async () => {
    const sup = await socketSupervisor();
    try {
        const w = world();
        w.loginScreen(URL_A);
        // fetch: undefined, so the notifier picks its own transport.
        await w.notifier({ supervisorSocket: sup.socketPath, fetch: undefined }).tick();
        assert.strictEqual(sup.requests.length, 1);
        const [req] = sup.requests;
        assert.strictEqual(req.method, 'POST');
        assert.strictEqual(req.url, '/core/api/services/persistent_notification/create');
        assert.strictEqual(req.headers.host, 'localhost');
        assert.strictEqual(req.headers.authorization, undefined, 'the socket identifies the app; no token is sent');
        assert.strictEqual(req.headers['content-type'], 'application/json');
        assert.strictEqual(req.body.notification_id, NOTIFICATION_ID);
        assert.ok(w.logs.some((m) => /posted/.test(m)));
    } finally {
        await sup.close();
    }
});

test('socket: a refusal is reported like any other HTTP failure', async () => {
    const sup = await socketSupervisor(403);
    try {
        const w = world();
        w.loginScreen(URL_A);
        const n = w.notifier({ supervisorSocket: sup.socketPath, fetch: undefined });
        await n.tick();
        await n.tick();
        assert.strictEqual(sup.requests.length, 2, 'the create is retried while it fails');
        assert.strictEqual(w.logs.filter((m) => /HTTP 403/.test(m)).length, 1);
    } finally {
        await sup.close();
    }
});

test('socket: an unreachable socket fails without falling back to TCP', async () => {
    const w = world();
    w.loginScreen(URL_A);
    const missing = path.join(os.tmpdir(), `ctp-no-such-${process.pid}`, 'supervisor.sock');
    // tick() never throws; the failure is logged and the link stays unposted.
    await w.notifier({ supervisorSocket: missing, fetch: undefined }).tick();
    assert.strictEqual(w.calls.length, 0, 'the TCP fetch is never used');
    assert.ok(w.logs.some((m) => /persistent_notification\.create failed: .*ENOENT/.test(m)));
});

test('socket: preferred over the token when both are present', async () => {
    const w = world();
    w.loginScreen(URL_A);
    await w.notifier({ supervisorSocket: '/run/supervisor/api/supervisor.sock' }).tick();
    const [call] = w.calls;
    assert.strictEqual(call.url, 'http://localhost/core/api/services/persistent_notification/create');
    assert.strictEqual(call.headers.Authorization, undefined);
});

// --- notification body ---

test('parentheses and whitespace in the URL cannot break the markdown link', () => {
    const { message } = notificationBody('https://claude.ai/oauth/authorize?x=(a b)');
    assert.ok(message.includes('](https://claude.ai/oauth/authorize?x=%28a%20b%29)'));
});

// --- loginNotifierFromEnv ---

test('from env: runs with a Supervisor token and the option on or unset', () => {
    assert.ok(loginNotifierFromEnv({ SUPERVISOR_TOKEN: 't' }));
    assert.ok(loginNotifierFromEnv({ SUPERVISOR_TOKEN: 't', LOGIN_NOTIFICATION: 'true' }));
});

test('from env: off when the option is false', () => {
    assert.strictEqual(loginNotifierFromEnv({ SUPERVISOR_TOKEN: 't', LOGIN_NOTIFICATION: 'false' }), null);
});

test('from env: off without a Supervisor token or socket (local dev, no HA)', () => {
    assert.strictEqual(loginNotifierFromEnv({}), null);
});

// supervisor_api_tcp: false withholds the token; the socket alone must do.
test('from env: runs with only a Supervisor socket', () => {
    assert.ok(loginNotifierFromEnv({ SUPERVISOR_SOCKET: '/run/supervisor/api/supervisor.sock' }));
});

test('from env: uses the socket when Supervisor provides both', async () => {
    const w = world();
    w.loginScreen(URL_A);
    const n = loginNotifierFromEnv(
        { SUPERVISOR_SOCKET: '/run/supervisor/api/supervisor.sock', SUPERVISOR_TOKEN: 't', HOME: '/home' },
        { execFile: w.execFile, readFile: w.readFile, fetch: w.fetch, now: () => NOW, log: { log: () => {} } },
    );
    await n.tick();
    assert.strictEqual(w.calls[0].url, 'http://localhost/core/api/services/persistent_notification/create');
    assert.strictEqual(w.calls[0].headers.Authorization, undefined);
});

test('from env: falls back to TCP and the token without a socket', async () => {
    const w = world();
    w.loginScreen(URL_A);
    const n = loginNotifierFromEnv(
        { SUPERVISOR_TOKEN: 't', HOME: '/home' },
        { execFile: w.execFile, readFile: w.readFile, fetch: w.fetch, now: () => NOW, log: { log: () => {} } },
    );
    await n.tick();
    assert.strictEqual(w.calls[0].url, 'http://supervisor/core/api/services/persistent_notification/create');
    assert.strictEqual(w.calls[0].headers.Authorization, 'Bearer t');
});

test('from env: off with token auth, where there is no browser login', () => {
    assert.strictEqual(loginNotifierFromEnv({ SUPERVISOR_TOKEN: 't', CLAUDE_CODE_OAUTH_TOKEN: 'sk' }), null);
});

(async () => {
    for (const { name, fn } of tests) {
        try {
            await fn();
            passed++;
            console.log(`ok - ${name}`);
        } catch (err) {
            console.error(`FAIL - ${name}`);
            console.error(err.stack || err.message);
            process.exitCode = 1;
        }
    }
    console.log(`\n${passed}/${tests.length} login-notifier tests passed`);
})();
