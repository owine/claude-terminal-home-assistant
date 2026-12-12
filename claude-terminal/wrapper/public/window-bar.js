'use strict';

// The header's window bar: a tab per tmux window of the session, + to open
// one, ✕ to close one; one 🪟 button and a list instead when the tabs do not
// fit (a phone). The state comes from api/windows (windows-api.js) and is
// polled while the page is visible, so windows opened with the tmux keys
// show up within a few seconds.
//
// Every device shows the same session: a switch here switches every browser,
// as Prefix + n does.
//
// Shipped to the browser (window.WindowBar) AND required by the Node test
// harness (module.exports): the wording and the render keys are tested there,
// the DOM by the integration test.
//
// Ported from ESJavadex/claude-code-ha 2.5.13 (4834905, 97c2c25), by Neil
// Sleightholm.
(function (root) {
    const POLL_MS = 3000;

    function gb(mb) {
        return (mb / 1024).toFixed(1) + ' GB';
    }

    function describe(w) {
        return `${w.index} ${w.label}`;
    }

    // Tooltip and list row: number, label, busy, memory
    function details(w) {
        return describe(w) + (w.busy ? ' (busy)' : '') +
            (typeof w.memoryMB === 'number' ? ` · ${w.memoryMB} MB` : '');
    }

    // What the tabs show, without the memory: when only the memory changed,
    // the tooltips are updated in place rather than the tabs rebuilt, so a
    // click in progress is not lost to a poll
    function barKey(state) {
        return JSON.stringify(state.windows.map((w) => [w.id, w.index, w.label, w.active, w.busy]));
    }

    // The 🪟 button's text: the current window's number of the total, and a
    // dot when a window you are not looking at is busy. Short: on a 360px
    // phone it shares a row with the input and five buttons.
    function menuText(state) {
        const active = state.windows.find((w) => w.active);
        const busy = state.windows.some((w) => w.busy && !w.active);
        return `\u{1FA9F} ${active ? active.index : '?'}/${state.windows.length}${busy ? ' ●' : ''}`;
    }

    // Closing asks first. A busy window gets the warning frame, with Cancel
    // focused so Enter does not close it by habit.
    function closeQuestion(w) {
        const name = `window ${w.index} ‘${w.label}’`;
        if (w.busy) {
            return {
                title: `⚠️ Close busy ${name}?`,
                text: w.claude
                    ? 'Claude is still working. Closing stops it partway, and whatever it is running ends. ' +
                      'The conversation is saved: claude -r resumes it.'
                    : 'A command is still running there. Closing ends it partway.',
                ok: 'Close anyway',
                warn: true
            };
        }
        return {
            title: `Close ${name}?`,
            text: w.claude
                ? 'Claude stops. The conversation is saved: claude -r resumes it.'
                : 'Whatever it is running ends.',
            ok: 'Close window',
            warn: false
        };
    }

    // Asked before + when memory is low; null when it is not
    // Before a new window. Memory that could not be read is asked about too:
    // no answer is not the same as enough.
    function lowMemoryQuestion(state) {
        if (!state) return null;
        const memory = state.memory || {};
        if (typeof memory.availableMB !== 'number') {
            const each = typeof memory.claudeMB === 'number' ? `, and each Claude uses about ${gb(memory.claudeMB)}` : '';
            return {
                title: 'Free memory unknown',
                text: `Free memory could not be checked${each}. Open another window anyway?`,
                ok: 'Open anyway',
                warn: false
            };
        }
        if (!memory.low) return null;
        return {
            title: '⚠️ Low memory',
            text: `Only ${gb(state.memory.availableMB)} of memory is free, and each Claude uses about ` +
                `${gb(state.memory.claudeMB)}. Open another window anyway?`,
            ok: 'Open anyway',
            warn: true
        };
    }

    const api = { POLL_MS, gb, describe, details, barKey, menuText, closeQuestion, lowMemoryQuestion };
    if (typeof module !== 'undefined' && module.exports) module.exports = api;
    if (root) root.WindowBar = api;
})(typeof self !== 'undefined' ? self : this);
