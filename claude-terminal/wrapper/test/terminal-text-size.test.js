'use strict';

// The terminal's text size, kept per browser (public/terminal-text-size.js).

const { test } = require('node:test');
const assert = require('node:assert');
const {
    createTextSize, clamp, load, applyTo, STORAGE_KEY, DEFAULT_SIZE, MIN_SIZE, MAX_SIZE
} = require('../public/terminal-text-size.js');

function memoryStorage(initial = {}) {
    const data = { ...initial };
    return {
        data,
        getItem: (k) => (k in data ? data[k] : null),
        setItem: (k, v) => { data[k] = String(v); },
        removeItem: (k) => { delete data[k]; }
    };
}

const throwingStorage = {
    getItem() { throw new Error('SecurityError'); },
    setItem() { throw new Error('QuotaExceededError'); },
    removeItem() { throw new Error('SecurityError'); }
};

// An xterm-shaped terminal with ttyd's fit(), counting refits
function fakeTerm(fontSize = DEFAULT_SIZE) {
    const term = { options: { fontSize }, fits: 0 };
    term.fit = () => { term.fits++; };
    return term;
}

// --- clamp / load ---

test('clamp keeps sizes in range and rounds them', () => {
    assert.strictEqual(clamp(4), MIN_SIZE);
    assert.strictEqual(clamp(99), MAX_SIZE);
    assert.strictEqual(clamp(14.6), 15);
    assert.strictEqual(clamp('20'), 20);
});

test('clamp turns junk into the default', () => {
    for (const junk of ['abc', NaN, Infinity, undefined, {}]) {
        assert.strictEqual(clamp(junk), DEFAULT_SIZE, String(junk));
    }
});

test('load: nothing saved, an empty value or no storage give the default', () => {
    assert.strictEqual(load(memoryStorage()), DEFAULT_SIZE);
    assert.strictEqual(load(memoryStorage({ [STORAGE_KEY]: '' })), DEFAULT_SIZE);
    assert.strictEqual(load(null), DEFAULT_SIZE);
});

test('load reads a saved size and clamps one edited out of range', () => {
    assert.strictEqual(load(memoryStorage({ [STORAGE_KEY]: '18' })), 18);
    assert.strictEqual(load(memoryStorage({ [STORAGE_KEY]: '400' })), MAX_SIZE);
});

test('load survives storage that throws (Safari private mode)', () => {
    assert.strictEqual(load(throwingStorage), DEFAULT_SIZE);
});

// --- applyTo ---

test('applyTo sets the size and refits with ttyd\'s fit()', () => {
    const term = fakeTerm();
    assert.strictEqual(applyTo(term, 18), true);
    assert.strictEqual(term.options.fontSize, 18);
    assert.strictEqual(term.fits, 1);
});

test('applyTo leaves a terminal already at that size alone', () => {
    const term = fakeTerm(18);
    assert.strictEqual(applyTo(term, 18), false);
    assert.strictEqual(term.fits, 0);
});

test('applyTo without fit() dispatches the resize event ttyd fits on', () => {
    const events = [];
    class FakeEvent { constructor(type) { this.type = type; } }
    const win = { Event: FakeEvent, dispatchEvent: (e) => events.push(e.type) };
    const term = { options: { fontSize: 13 }, element: { ownerDocument: { defaultView: win } } };
    assert.strictEqual(applyTo(term, 16), true);
    assert.deepStrictEqual(events, ['resize']);
});

test('applyTo ignores a missing terminal', () => {
    assert.strictEqual(applyTo(null, 16), false);
    assert.strictEqual(applyTo({}, 16), false);
});

// --- createTextSize ---

test('reports the saved size at once, before any terminal exists', () => {
    const seen = [];
    const control = createTextSize({ storage: memoryStorage({ [STORAGE_KEY]: '20' }), onChange: (s) => seen.push(s) });
    assert.strictEqual(control.size(), 20);
    assert.deepStrictEqual(seen, [20]);
});

test('attach applies the saved size to each new terminal (a reconnect brings a new one)', () => {
    const control = createTextSize({ storage: memoryStorage({ [STORAGE_KEY]: '20' }) });
    const first = fakeTerm();
    control.attach(first);
    assert.strictEqual(first.options.fontSize, 20);
    const second = fakeTerm();
    control.attach(second);
    assert.strictEqual(second.options.fontSize, 20);
});

test('step changes the live terminal, saves, and reports', () => {
    const storage = memoryStorage();
    const seen = [];
    const control = createTextSize({ storage, onChange: (s) => seen.push(s) });
    const term = fakeTerm();
    control.attach(term);
    assert.strictEqual(control.step(1), 14);
    assert.strictEqual(control.step(1), 15);
    assert.strictEqual(term.options.fontSize, 15);
    assert.strictEqual(storage.data[STORAGE_KEY], '15');
    assert.deepStrictEqual(seen, [13, 14, 15]);
});

test('step stops at the limits without reporting a non-change', () => {
    const seen = [];
    const control = createTextSize({ storage: memoryStorage({ [STORAGE_KEY]: String(MAX_SIZE) }), onChange: (s) => seen.push(s) });
    assert.strictEqual(control.step(1), MAX_SIZE);
    assert.deepStrictEqual(seen, [MAX_SIZE]);
});

test('reset goes back to the default and forgets the saved size', () => {
    const storage = memoryStorage({ [STORAGE_KEY]: '22' });
    const control = createTextSize({ storage });
    const term = fakeTerm();
    control.attach(term);
    assert.strictEqual(control.reset(), DEFAULT_SIZE);
    assert.strictEqual(term.options.fontSize, DEFAULT_SIZE);
    assert.ok(!(STORAGE_KEY in storage.data));
});

test('a change before the terminal loads applies when it is attached', () => {
    const control = createTextSize({ storage: memoryStorage() });
    control.set(17);
    const term = fakeTerm();
    control.attach(term);
    assert.strictEqual(term.options.fontSize, 17);
});

test('still works without storage, for this page only', () => {
    const control = createTextSize({ storage: throwingStorage });
    const term = fakeTerm();
    control.attach(term);
    assert.strictEqual(control.step(2), 15);
    assert.strictEqual(term.options.fontSize, 15);
});

test('a terminal that throws is logged, never thrown to the load handler', () => {
    const logged = [];
    const control = createTextSize({ storage: memoryStorage({ [STORAGE_KEY]: '20' }), log: (...a) => logged.push(a) });
    const broken = { options: { fontSize: 13 }, fit() { throw new Error('disposed'); } };
    assert.doesNotThrow(() => control.attach(broken));
    assert.doesNotThrow(() => control.step(1));
    assert.strictEqual(logged.length, 2);
});

test('reload takes a size another tab saved, without writing it back', () => {
    const storage = memoryStorage({ [STORAGE_KEY]: '14' });
    const seen = [];
    const control = createTextSize({ storage, onChange: (s) => seen.push(s) });
    const term = fakeTerm();
    control.attach(term);
    storage.data[STORAGE_KEY] = '20';   // the other tab
    assert.strictEqual(control.reload(), 20);
    assert.strictEqual(term.options.fontSize, 20);
    assert.deepStrictEqual(seen, [14, 20]);
    // Its next step starts from 20, not the 14 it loaded at start
    assert.strictEqual(control.step(1), 21);
    // Cleared in the other tab: back to the default
    delete storage.data[STORAGE_KEY];
    assert.strictEqual(control.reload(), DEFAULT_SIZE);
    // Nothing new: no report
    control.reload();
    assert.deepStrictEqual(seen, [14, 20, 21, DEFAULT_SIZE]);
});
