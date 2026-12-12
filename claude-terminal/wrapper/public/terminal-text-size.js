'use strict';

// The terminal's text size, kept per browser.
//
// ttyd's --client-option fontSize would give every browser one size: a size
// that reads well on a 4K screen leaves a phone with few columns, and the
// other way round. Browser zoom enlarges the whole page (and, inside Home
// Assistant, HA's own UI with it). So the header's Aa control sets xterm's
// fontSize in this browser only and keeps it in localStorage; a phone and a
// desktop each keep their own size, with no app option or restart.
//
// index.html calls attach(term) each time it finds ttyd's terminal, after
// every frame load (a reconnect brings a new instance), so the saved size is
// applied again. ttyd 1.7.7 exposes the instance as window.term and its fit
// addon as term.fit(): the rows and columns follow the new size at once.
//
// Shipped to the browser (window.TerminalTextSize) AND required by the Node
// test harness (module.exports).
//
// Ported from ESJavadex/claude-code-ha 2.5.14 (a8284cb, b6ab436), by Thomas
// Maimann Andersen.
(function (root) {
    const STORAGE_KEY = 'terminalFontSize';
    const DEFAULT_SIZE = 13; // ttyd's own
    const MIN_SIZE = 8;
    const MAX_SIZE = 32;

    function clamp(size) {
        const n = Math.round(Number(size));
        if (!Number.isFinite(n)) return DEFAULT_SIZE;
        return Math.min(MAX_SIZE, Math.max(MIN_SIZE, n));
    }

    // Storage can be missing or throw (Safari private mode, storage blocked):
    // the size then lasts until the page reloads.
    function load(storage) {
        let saved = null;
        try {
            saved = storage ? storage.getItem(STORAGE_KEY) : null;
        } catch { /* unavailable */ }
        return saved === null || saved === '' ? DEFAULT_SIZE : clamp(saved);
    }

    function save(storage, size) {
        try {
            if (!storage) return;
            // The default is not stored, so a later change of default reaches
            // everyone who never picked a size.
            if (size === DEFAULT_SIZE) storage.removeItem(STORAGE_KEY);
            else storage.setItem(STORAGE_KEY, String(size));
        } catch { /* unavailable */ }
    }

    // Set the size on one terminal and refit it. True when it changed. A
    // terminal without term.fit (not ttyd's) gets the resize event ttyd fits
    // on instead.
    function applyTo(term, size) {
        if (!term || !term.options || term.options.fontSize === size) return false;
        term.options.fontSize = size;
        if (typeof term.fit === 'function') {
            term.fit();
        } else {
            const win = term.element && term.element.ownerDocument && term.element.ownerDocument.defaultView;
            if (win && typeof win.Event === 'function') win.dispatchEvent(new win.Event('resize'));
        }
        return true;
    }

    /**
     * A size control for this browser. onChange(size) runs at once and after
     * every change. Errors from a terminal (one that went away mid-reload)
     * are logged, never thrown: the control is a convenience, and the page's
     * load handler must go on to register the clipboard and key handlers.
     */
    function createTextSize({ storage = null, onChange = () => {}, log = console.error } = {}) {
        let size = load(storage);
        let term = null;

        function apply() {
            try {
                applyTo(term, size);
            } catch (e) {
                log('[text-size] could not set the terminal text size:', e);
            }
        }

        function set(next) {
            const n = clamp(next);
            if (n !== size) {
                size = n;
                save(storage, size);
                apply();
                onChange(size);
            }
            return size;
        }

        // Another tab of this page saved a size (its `storage` event): take
        // it, so this tab shows it too and its next step starts from it
        // rather than writing back the size it loaded at start.
        function reload() {
            const saved = load(storage);
            if (saved !== size) {
                size = saved;
                apply();
                onChange(size);
            }
            return size;
        }

        onChange(size);

        return {
            size: () => size,
            set,
            step: (delta) => set(size + delta),
            reset: () => set(DEFAULT_SIZE),
            reload,
            attach(next) {
                term = next || null;
                apply();
            }
        };
    }

    const api = { createTextSize, clamp, load, applyTo, STORAGE_KEY, DEFAULT_SIZE, MIN_SIZE, MAX_SIZE };
    if (typeof module !== 'undefined' && module.exports) module.exports = api;
    if (root) root.TerminalTextSize = api;
})(typeof self !== 'undefined' ? self : this);
