'use strict';

// The window bar's API: the tmux windows of the app's one session, `claude`.
//
// Every browser shows that one session, so a switch made here switches every
// device, the same as Prefix + n. A new window starts like the first one: the
// session's CTP_LAUNCH_COMMAND (set by run.sh's tmux_session_args) runs
// Claude, or the session picker with auto_launch_claude off, then a login
// shell.
//
// Windows are addressed by their tmux id (@3), never their number: numbers
// move when a window closes (renumber-windows), and closing the wrong one
// would end someone's work. The last window is not closed from here. tmux
// would end the session with it; ttyd's `new-session -A` brings a fresh one
// back (run.sh), but whatever ran is gone, and a button should not do that.
// Closes run one at a time, each checking the windows afresh, so two devices
// closing at once cannot both pass that check.
//
// What a window runs is read from /proc and from Claude Code's screen. Neither
// is an interface: the busy footer is Claude Code's text, and its process
// names are not documented. Both fail open, as the Scratchpad tab does: a
// Claude not recognised is labelled by its command, and one whose footer
// changed is never shown busy. Nothing here decides anything that matters on
// a guess: closing a window always asks first, busy or not.
//
// tmux always runs through execFile with an argument array; ids are checked
// against WINDOW_ID and against the session's own windows before use.
//
// Ported from ESJavadex/claude-code-ha 2.5.13 (4834905, 97c2c25, 1e4c868), by
// Neil Sleightholm.

const fsp = require('node:fs/promises');
const path = require('node:path');
const { execFile } = require('node:child_process');
const express = require('express');
const { looksLikeClaude } = require('./scratchpad');
const { createCrossSiteGuard } = require('./http-guards');

const SESSION = 'claude';
// Below this much free memory, + asks before opening another window. About
// two Claudes' worth: each uses roughly 450-500 MB (measured upstream).
const LOW_MEMORY_MB = 1024;
const CLAUDE_MB_ESTIMATE = 500;

// A Claude is busy while its footer offers "esc to interrupt" (it is working,
// or waiting on a command it runs) or counts background shells ("1 shell ·
// ↓ to manage": idle at the prompt, but a command it started still runs).
// Only the footer counts: the lines below the input box's bottom border (a
// row of ─), so the same words quoted in the conversation do not.
const BUSY_FOOTER = /esc to interrupt|\b\d+ shells?\b.*to manage/;
const RULE = /^\s*─{8,}\s*$/;
// A shell window is busy while something else runs in its foreground
const SHELLS = new Set(['bash', 'sh', 'ash', 'zsh', 'fish', 'dash']);

// pane_title last: a program sets it, so it may hold anything but a newline
// (tmux drops control characters), tabs included
const FIELDS = ['window_id', 'window_index', 'window_name', 'window_active',
    'automatic-rename', 'pane_pid', 'pane_current_command', 'pane_title'];
const FORMAT = FIELDS.map((f) => `#{${f}}`).join('\t');
const WINDOW_ID = /^@\d{1,6}$/;

// What a new window runs: the session's launch command, then a login shell,
// the same as the first window (tmux_session_args in run.sh). The variable
// is expanded by the pane's shell, never by this process. `:` if it is
// missing, so the window still opens a shell rather than dying at once.
const NEW_WINDOW_COMMAND =
    'TERM=xterm-256color COLORTERM=truecolor bash -l -c "${CTP_LAUNCH_COMMAND:-:}; exec bash -l"';

function runTmux(args) {
    return new Promise((resolve) => {
        execFile('tmux', args, { timeout: 5000, maxBuffer: 1024 * 1024 }, (err, stdout, stderr) => {
            resolve({ ok: !err, stdout: String(stdout || ''), stderr: String(stderr || '').trim() });
        });
    });
}

function claudeBusy(screen) {
    const lines = String(screen || '').split('\n').filter((line) => line.trim());
    let rule = -1;
    for (let i = lines.length - 1; i >= 0; i--) {
        if (RULE.test(lines[i])) { rule = i; break; }
    }
    // No input box found: the last line only
    const footer = rule >= 0 ? lines.slice(rule + 1) : lines.slice(-1);
    return footer.some((line) => BUSY_FOOTER.test(line));
}

// A process name (the kernel's comm) that is Claude Code: its binary is
// called claude, and it may set its title to its version (2.1.327)
function isClaudeName(name) {
    return name === 'claude' || /^\d+\.\d+\.\d+/.test(name);
}

/**
 * The conversation's name, from the terminal title Claude Code sets: a status
 * mark ("✳ ", or a spinner while it works) and the topic it gave the
 * conversation, usually the name /resume lists. Null until it has one (the
 * title is then "✳ Claude Code"), and for any title without the mark: tmux's
 * own default is the host name, which Claude has not replaced yet while it
 * starts or waits at its login screen.
 */
function conversationName(title) {
    const match = /^[^\p{L}\p{N}\s]+\s+(.*)$/u.exec(String(title || ''));
    const name = match ? match[1].trim().slice(0, 80) : '';
    return name && name !== 'Claude Code' ? name : null;
}

/**
 * The label for a window. tmux names a window after its pane's command, which
 * for the launch command's `bash -l -c` is bash, so every window would say
 * bash. Look at what runs in it instead: Claude (by its conversation's name
 * when it has one) or the session picker. A name set with Prefix + , is kept
 * as it is: renaming turns the window's automatic-rename off, which tells it
 * apart from tmux's own names, the stale one tmux has not caught up on yet
 * and copy mode's [tmux] included. The session picker's labels
 * (claude-session-picker.sh) follow the same rules.
 */
function windowLabel(window, tree) {
    if (window.named && window.name) return window.name;
    if (tree.claude) return conversationName(window.title) || 'claude';
    if (tree.picker) return 'picker';
    return window.command || window.name || '';
}

function parseWindows(stdout) {
    return String(stdout).split('\n').filter(Boolean).map((line) => {
        const [id, index, name, active, autoRename, pid, command, ...title] = line.split('\t');
        return {
            id,
            index: Number(index),
            name: name || '',
            active: active === '1',
            named: autoRename === '0',
            pid: Number(pid),
            command: command || '',
            title: title.join(' ')
        };
    }).filter((w) => WINDOW_ID.test(w.id));
}

/** MemAvailable from /proc/meminfo, in MB, or null if it cannot be read */
async function availableMemoryMB(procDir = '/proc') {
    try {
        const match = /^MemAvailable:\s+(\d+) kB/m.exec(await fsp.readFile(path.join(procDir, 'meminfo'), 'utf8'));
        return match ? Math.round(Number(match[1]) / 1024) : null;
    } catch {
        return null;
    }
}

/**
 * Each pane's process tree, keyed by its root pid: the shell and everything
 * below it (Claude, its tools, a build it runs). Its resident memory in MB,
 * and whether Claude or the session picker runs in it. A process that exits
 * mid-read is skipped.
 */
async function processTrees(rootPids, procDir = '/proc') {
    const children = new Map();
    const rss = new Map();
    const claude = new Set();
    const picker = new Set();
    let entries = [];
    try { entries = await fsp.readdir(procDir); } catch { /* no /proc */ }
    await Promise.all(entries.filter((e) => /^\d+$/.test(e)).map(async (entry) => {
        const pid = Number(entry);
        let status;
        try {
            // status, not statm: its sizes are in kB whatever the kernel's
            // page size (a Pi 5 kernel uses 16 kB pages)
            status = await fsp.readFile(path.join(procDir, entry, 'status'), 'utf8');
        } catch {
            return;   // gone while reading
        }
        const ppid = Number(/^PPid:\s+(\d+)/m.exec(status)?.[1]);
        const name = /^Name:\s+(.*)$/m.exec(status)?.[1] || '';
        rss.set(pid, Number(/^VmRSS:\s+(\d+) kB/m.exec(status)?.[1] || 0) * 1024);
        if (!children.has(ppid)) children.set(ppid, []);
        children.get(ppid).push(pid);
        // The kernel cuts comm to 15 letters: claude-session-picker
        if (name.startsWith('claude-session')) picker.add(pid);
        if (isClaudeName(name)) {
            claude.add(pid);
        } else if (name === 'node' || name === 'bun') {
            // An npm-installed Claude runs as node with claude in its argv,
            // the test the Scratchpad tab uses for a live session
            try {
                if (looksLikeClaude(await fsp.readFile(path.join(procDir, entry, 'cmdline'), 'utf8'))) claude.add(pid);
            } catch { /* gone */ }
        }
    }));
    const result = {};
    for (const root of rootPids) {
        const tree = { memoryMB: null, claude: false, picker: false };
        let total = 0;
        const seen = new Set();
        const stack = [root];
        while (stack.length) {
            const pid = stack.pop();
            if (seen.has(pid)) continue;
            seen.add(pid);
            total += rss.get(pid) || 0;
            if (claude.has(pid)) tree.claude = true;
            if (picker.has(pid)) tree.picker = true;
            stack.push(...(children.get(pid) || []));
        }
        if (rss.size) tree.memoryMB = Math.round(total / (1024 * 1024));
        result[root] = tree;
    }
    return result;
}

/** A failure the router answers with `status` and `error`. */
class WindowsError extends Error {
    constructor(status, message) {
        super(message);
        this.status = status;
    }
}

const NOT_RUNNING = 'The terminal session is not running';

function createWindows({ tmux = runTmux, procDir = '/proc' } = {}) {
    async function isBusy(w, tree) {
        if (!tree.claude) return !SHELLS.has(w.command) && !tree.picker;
        const res = await tmux(['capture-pane', '-p', '-t', w.id]);
        return res.ok && claudeBusy(res.stdout);
    }

    async function list() {
        const res = await tmux(['list-windows', '-t', `=${SESSION}`, '-F', FORMAT]);
        if (!res.ok) throw new WindowsError(503, NOT_RUNNING);
        const windows = parseWindows(res.stdout);
        const [trees, availableMB] = await Promise.all([
            processTrees(windows.map((w) => w.pid), procDir),
            availableMemoryMB(procDir)
        ]);
        return {
            windows: await Promise.all(windows.map(async (w) => {
                const tree = trees[w.pid] || { memoryMB: null, claude: false, picker: false };
                return {
                    id: w.id,
                    index: w.index,
                    label: windowLabel(w, tree),
                    active: w.active,
                    claude: tree.claude,
                    busy: await isBusy(w, tree),
                    memoryMB: tree.memoryMB
                };
            })),
            memory: {
                availableMB,
                claudeMB: CLAUDE_MB_ESTIMATE,
                low: availableMB !== null && availableMB < LOW_MEMORY_MB
            }
        };
    }

    // Just the ids, read fresh: list() also reads /proc and every screen
    async function windowIds() {
        const res = await tmux(['list-windows', '-t', `=${SESSION}`, '-F', '#{window_id}']);
        if (!res.ok) throw new WindowsError(503, NOT_RUNNING);
        return res.stdout.split('\n').filter(Boolean);
    }

    async function known(id) {
        if (!WINDOW_ID.test(String(id))) throw new WindowsError(400, 'Not a window id');
        const ids = await windowIds();
        if (!ids.includes(id)) throw new WindowsError(404, 'That window has already closed');
        return ids;
    }

    async function open() {
        // Becomes the current window. -c: a window opened by a client outside
        // tmux (this process) starts in that client's folder, not the session's
        const res = await tmux(['new-window', '-t', `=${SESSION}:`, '-c', '#{session_path}', NEW_WINDOW_COMMAND]);
        if (!res.ok) throw new WindowsError(/no such session|can't find session/i.test(res.stderr) ? 503 : 500,
            res.stderr || 'Could not open a window');
        return list();
    }

    async function select(id) {
        await known(id);
        const res = await tmux(['select-window', '-t', id]);
        if (!res.ok) throw new WindowsError(500, res.stderr || 'Could not switch');
        return list();
    }

    let closing = Promise.resolve();
    function oneAtATime(fn) {
        const run = closing.then(fn);
        closing = run.catch(() => {});
        return run;
    }

    async function close(id) {
        await oneAtATime(async () => {
            const ids = await known(id);
            if (ids.length < 2) throw new WindowsError(409, 'The last window stays open: closing it would end the session');
            const res = await tmux(['kill-window', '-t', id]);
            if (!res.ok) throw new WindowsError(500, res.stderr || 'Could not close the window');
        });
        return list();
    }

    return { list, open, select, close };
}

/**
 * GET /, POST / (new window), POST /:id/select, POST /:id/close. Each answer
 * is the windows as they are afterwards. The POSTs change what every device
 * sees and can end what runs in a window, so a cross-site guard stands in
 * front of them that refuses same-site pages too, as uploads' does (another
 * app's page on this host can send a no-cors POST); before the limiter, so a
 * refused request costs no one's budget. `guard` replaces it in tests.
 */
function createWindowsRouter({ windows, limiter, guard, log = console.error }) {
    const router = express.Router();
    const sameOrigin = guard || createCrossSiteGuard({
        log,
        message: 'Terminal windows cannot be changed from another site.',
        allowSameSite: false,
    });
    router.use((req, res, next) => {
        res.set('Cache-Control', 'no-store');
        next();
    });

    const answer = (fn) => async (req, res) => {
        try {
            res.json(await fn(req));
        } catch (err) {
            if (err instanceof WindowsError) return res.status(err.status).json({ error: err.message });
            log('[windows] request failed:', err);
            res.status(500).json({ error: 'Could not read the terminal windows' });
        }
    };

    router.get('/', limiter, answer(() => windows.list()));
    router.post('/', sameOrigin, limiter, answer(() => windows.open()));
    router.post('/:id/select', sameOrigin, limiter, answer((req) => windows.select(req.params.id)));
    router.post('/:id/close', sameOrigin, limiter, answer((req) => windows.close(req.params.id)));
    return router;
}

module.exports = {
    createWindows, createWindowsRouter, claudeBusy, conversationName, windowLabel, parseWindows,
    processTrees, availableMemoryMB, isClaudeName, WindowsError,
    SESSION, LOW_MEMORY_MB, CLAUDE_MB_ESTIMATE, NEW_WINDOW_COMMAND, WINDOW_ID
};
