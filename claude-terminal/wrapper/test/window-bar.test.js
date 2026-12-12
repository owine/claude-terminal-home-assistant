'use strict';

// The window bar's wording and render keys (public/window-bar.js). The DOM is
// covered by the integration test.

const { test } = require('node:test');
const assert = require('node:assert');
const WB = require('../public/window-bar.js');

const win = (o) => ({ id: '@1', index: 1, label: 'claude', active: false, claude: true, busy: false, memoryMB: 480, ...o });

test('details: number, label, busy and memory', () => {
    assert.strictEqual(WB.details(win()), '1 claude · 480 MB');
    assert.strictEqual(WB.details(win({ busy: true, memoryMB: null })), '1 claude (busy)');
});

test('the bar key ignores memory, so a poll that only moves it rebuilds nothing', () => {
    const a = { windows: [win({ memoryMB: 400 })] };
    const b = { windows: [win({ memoryMB: 512 })] };
    assert.strictEqual(WB.barKey(a), WB.barKey(b));
    assert.notStrictEqual(WB.barKey(a), WB.barKey({ windows: [win({ busy: true })] }));
    assert.notStrictEqual(WB.barKey(a), WB.barKey({ windows: [win({ label: 'Fix the lights' })] }));
});

test('menu text: current of total, with a dot for another busy window', () => {
    const state = { windows: [win({ active: true }), win({ id: '@2', index: 2 })] };
    assert.strictEqual(WB.menuText(state), '\u{1FA9F} 1/2');
    state.windows[1].busy = true;
    assert.strictEqual(WB.menuText(state), '\u{1FA9F} 1/2 ●');
    // Only the current one busy: you are looking at it, no dot
    assert.strictEqual(WB.menuText({ windows: [win({ active: true, busy: true })] }), '\u{1FA9F} 1/1');
});

test('closing an idle window asks plainly', () => {
    const q = WB.closeQuestion(win({ label: 'Fix the lights' }));
    assert.strictEqual(q.warn, false);
    assert.match(q.title, /^Close window 1 ‘Fix the lights’\?$/);
    assert.match(q.text, /claude -r resumes it/);
});

test('closing a busy window warns, and says what ends', () => {
    const claude = WB.closeQuestion(win({ busy: true }));
    assert.strictEqual(claude.warn, true);
    assert.strictEqual(claude.ok, 'Close anyway');
    assert.match(claude.text, /Claude is still working/);
    const shell = WB.closeQuestion(win({ busy: true, claude: false, label: 'bash' }));
    assert.match(shell.text, /A command is still running/);
});

test('low memory asks before +, otherwise nothing', () => {
    assert.strictEqual(WB.lowMemoryQuestion({ memory: { low: false, availableMB: 4096, claudeMB: 500 } }), null);
    assert.strictEqual(WB.lowMemoryQuestion(null), null);
    const unknown = WB.lowMemoryQuestion({ memory: { low: false, availableMB: null, claudeMB: 500 } });
    assert.strictEqual(unknown.title, 'Free memory unknown');
    assert.match(unknown.text, /could not be checked, and each Claude uses about 0\.5 GB\. Open another/);
    assert.strictEqual(unknown.warn, false);
    assert.match(WB.lowMemoryQuestion({ windows: [] }).text, /^Free memory could not be checked\. Open/);
    const q = WB.lowMemoryQuestion({ memory: { low: true, availableMB: 700, claudeMB: 500 } });
    assert.strictEqual(q.warn, true);
    assert.match(q.text, /Only 0\.7 GB of memory is free, and each Claude uses about 0\.5 GB/);
});
