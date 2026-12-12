#!/usr/bin/env node

/**
 * Claude Terminal Pro - Wrapper Service
 *
 * Express server that wraps ttyd with a custom UI and additional features.
 * Designed for resource-constrained environments (Raspberry Pi).
 *
 * Features:
 * - Serves HTML interface with embedded ttyd terminal
 * - WebSocket proxy for Home Assistant ingress compatibility
 * - Image uploads via POST /upload (paste/drag-drop)
 * - Read-only /config browser and HA config check for the Files sidebar (/api/files)
 * - File and folder (zip) downloads from /config for the Files sidebar
 * - File uploads into /config for the Files sidebar (inbox or a chosen folder)
 * - Read-only Claude Code scratchpad browser for the Files sidebar (/api/scratchpad)
 * - ARM-compatible (no native dependencies)
 */

const express = require('express');
const http = require('http');
const multer = require('multer');
const path = require('path');
const fs = require('fs');
const { createProxyMiddleware } = require('http-proxy-middleware');
const { cacheControlFor } = require('./cache-policy');
const { handleProxyError, createProxyLogger } = require('./proxy-error');
const {
    createRateLimiter,
    createOriginGuard,
    createUpgradeGuard,
    createPeerGuard,
    createRequestDeadline,
    errorResponseFor,
    INVALID_FILE_TYPE,
} = require('./http-guards');
const { uploadFilename, isAllowedImageMime, IMAGE_UPLOAD_LIMITS } = require('./upload-naming');
const { loginNotifierFromEnv } = require('./login-notifier');
const { createFilesApi, createFilesRouter, createHaCheck } = require('./files-api');
const { createWindows, createWindowsRouter } = require('./windows-api');
const { createDownloads, createDownloadRouter, createZipSlots } = require('./files-download');
const { createScratchpads, createScratchpadRouter } = require('./scratchpad');
const { createUploads, createUploadRouter, uploadMaxBytes, uploadRequestTimeoutMs } = require('./files-upload');
const { createPartRecord } = require('./upload-parts');

const app = express();
const PORT = process.env.WRAPPER_PORT || 7680;
// Baked into the image from the builder's BUILD_VERSION (see Dockerfile);
// empty in local and CI test builds.
const ADDON_VERSION = process.env.ADDON_VERSION || '';
const TTYD_PORT = process.env.TTYD_PORT || 7681;
const UPLOAD_DIR = process.env.UPLOAD_DIR || '/data/images';

// Rate limiters: generous for general use, stricter for uploads
const generalLimiter = createRateLimiter({ windowMs: 60000, max: 60 });
const uploadLimiter = createRateLimiter({ windowMs: 60000, max: 10, message: 'Upload rate limit exceeded, try again in a minute' });
// Files sidebar. Its own buckets: expanding folders is bursty and must not eat
// into /health's, and behind ingress every browser shares one client address.
// The config check runs a process, so it gets the strict one.
const filesLimiter = createRateLimiter({ windowMs: 60000, max: 240, message: 'Too many file requests, try again in a minute' });
const haCheckLimiter = createRateLimiter({ windowMs: 60000, max: 6, message: 'Too many configuration checks, try again in a minute' });
// A zip walks a folder and deflates up to 200 MB on the Pi. The UI makes two
// requests per zip (check=1, then the download). The integration test budgets
// its requests against this max (ZIP_LIMIT in
// test/integration/mouse-and-clipboard.mjs); change both together.
const zipLimiter = createRateLimiter({ windowMs: 60000, max: 20, message: 'Too many zip downloads, try again in a minute' });
// Files sidebar uploads, one file per request: a dropped handful must not meet
// the image limiter's 10. Their check=1 preflights count against filesLimiter,
// and answer this limiter's 429 (asked without spending) once it is used up.
// The integration test budgets its uploads against this max (UPLOAD_LIMIT in
// test/integration/mouse-and-clipboard.mjs); change both together.
// Window bar: every open page polls every 3 s (20 a minute), and behind
// ingress every browser shares one client address: room for 30 pages.
const windowsLimiter = createRateLimiter({ windowMs: 60000, max: 600, message: 'Too many window requests, try again in a minute' });
const filesUploadLimiter = createRateLimiter({ windowMs: 60000, max: 60, message: 'Too many uploads, try again in a minute' });

// Ensure upload directory exists
if (!fs.existsSync(UPLOAD_DIR)) {
    fs.mkdirSync(UPLOAD_DIR, { recursive: true, mode: 0o755 });
    console.log(`Created upload directory: ${UPLOAD_DIR}`);
}

// Configure multer for image uploads
const storage = multer.diskStorage({
    destination: (req, file, cb) => {
        cb(null, UPLOAD_DIR);
    },
    // Random suffix: two same-millisecond uploads used to collide and the
    // second silently overwrote the first. Extension from the filter-checked
    // mimetype, never the client's originalname: the path is typed into a
    // shell. See upload-naming.js.
    filename: (req, file, cb) => {
        try {
            cb(null, uploadFilename(file.mimetype));
        } catch (err) {
            err.code = INVALID_FILE_TYPE;
            cb(err);
        }
    }
});

const upload = multer({
    storage: storage,
    // One image of at most 10 MB, and nothing else. The terminal routes
    // bigger images to the Files inbox by the same constant
    // (public/upload-client.js).
    limits: IMAGE_UPLOAD_LIMITS,
    fileFilter: (req, file, cb) => {
        // Accept images only - the same table the filename is derived from
        if (isAllowedImageMime(file.mimetype)) {
            cb(null, true);
        } else {
            const err = new Error('Only image files are allowed');
            // Untagged, this reached the error handler as a plain Error and
            // was reported as a 500 - the add-on claiming it had broken when
            // the upload was simply refused.
            err.code = INVALID_FILE_TYPE;
            cb(err);
        }
    }
});

// First of all: who may connect. Unpublished, 7680 is still reachable from
// every container on the hassio network; only the ingress proxy and loopback
// are admitted then, and with proxy_token set, in either mode, a peer that
// sends it. See createPeerGuard (http-guards.js).
const peerGuard = createPeerGuard();
app.use(peerGuard.middleware);

// CSRF protection for state-changing requests (POST). See http-guards.js.
app.use(createOriginGuard());

// API routes MUST come before static files middleware
// Otherwise static middleware will intercept API requests

// Health check endpoint
app.get('/health', generalLimiter, (req, res) => {
    res.json({ status: 'ok', version: ADDON_VERSION });
});

// Provide ttyd port to frontend (no longer exposes internal paths)
app.get('/config', generalLimiter, (req, res) => {
    res.json({
        ttydPort: TTYD_PORT,
        version: ADDON_VERSION
    });
});

// The image upload's own bounds on its body, inside server.requestTimeout,
// which is server-wide and raised to 30 minutes or more for the Files uploads
// (see below): cut off after a minute without a byte, as Files uploads are,
// or 11 minutes in all, which a 10 MB image at the 128 kbit/s the Files
// uploads allow for takes. Not Node's former 5 minutes: that cut off an image
// at the cap below 280 kbit/s. See createRequestDeadline (http-guards.js).
const imageDeadline = createRequestDeadline({ totalMs: 11 * 60 * 1000, idleMs: 60 * 1000 });

// Image upload endpoint (stricter rate limit)
app.post('/upload', uploadLimiter, imageDeadline, upload.single('image'), (req, res) => {
    if (!req.file) {
        return res.status(400).json({ error: 'No image file provided' });
    }

    const filePath = path.resolve(UPLOAD_DIR, req.file.filename);
    if (!filePath.startsWith(path.resolve(UPLOAD_DIR) + path.sep) && filePath !== path.resolve(UPLOAD_DIR)) {
        fs.unlink(req.file.path, () => {});
        return res.status(400).json({ error: 'Invalid filename' });
    }
    console.log(`Image uploaded: ${filePath} (${(req.file.size / 1024).toFixed(2)} KB)`);

    res.json({
        success: true,
        path: filePath,
        filename: req.file.filename,
        size: req.file.size
    });
});

// Files sidebar: read-only /config browser and `ha core check` (files-api.js).
// FILES_ROOT is a test seam; production browses /config.
const filesApi = createFilesApi({ root: process.env.FILES_ROOT || '/config' });
app.use('/api/files', createFilesRouter({
    api: filesApi,
    haCheck: createHaCheck(),
    readLimiter: filesLimiter,
    checkLimiter: haCheckLimiter,
}));
// One zip budget for every download router: the Files tab's and each
// Scratchpad session's (files-download.js, createZipSlots).
const zipSlots = createZipSlots();
// Downloads (files-download.js): the same api instance, so the same root,
// resolve() and tiers as above. Still among the API routes: before the
// terminal proxy and static files.
app.use('/api/files', createDownloadRouter({
    downloads: createDownloads({ api: filesApi }),
    fileLimiter: filesLimiter,
    zipLimiter,
    zipSlots,
}));
// Uploads (files-upload.js): the same api instance again. The part record
// lives in /data, beside the add-on's other state; UPLOAD_PARTS_FILE is a test
// seam. start() deletes the parts a crash left, before any upload can begin
// (every record change queues behind it), and never rejects.
const partRecord = createPartRecord({
    file: process.env.UPLOAD_PARTS_FILE || '/data/upload-parts',
    root: filesApi.root,
});
partRecord.start();
const uploadLimit = uploadMaxBytes(process.env.UPLOAD_MAX_MB);
app.use('/api/files', createUploadRouter({
    uploads: createUploads({ api: filesApi, record: partRecord, maxBytes: uploadLimit }),
    uploadLimiter: filesUploadLimiter,
    checkLimiter: filesLimiter,
}));
// Scratchpad tab (scratchpad.js): Claude Code sessions' scratchpad folders,
// read-only. SCRATCH_SESSIONS_DIR and SCRATCH_TMP_ROOT are test seams.
app.use('/api/scratchpad', createScratchpadRouter({
    scratchpads: createScratchpads({
        sessionsDir: process.env.SCRATCH_SESSIONS_DIR || undefined,
        tmpRoot: process.env.SCRATCH_TMP_ROOT || undefined,
    }),
    filesLimiter,
    zipLimiter,
    zipSlots,
}));

// Window bar (windows-api.js): the tmux session's windows, to list, switch,
// open and close from the header.
app.use('/api/windows', createWindowsRouter({ windows: createWindows(), limiter: windowsLimiter }));

// Proxy endpoint for ttyd terminal
// This allows ttyd to work through Home Assistant ingress
// Handles both HTTP and WebSocket connections
const terminalProxy = createProxyMiddleware({
    // 127.0.0.1, not localhost: ttyd binds IPv4 loopback only (run.sh), and
    // localhost may resolve to ::1 first.
    target: `http://127.0.0.1:${TTYD_PORT}`,
    changeOrigin: true,
    // Not `ws: true`. That makes the middleware subscribe its own 'upgrade'
    // listener on the server the first time an HTTP request comes through
    // /terminal, and Node runs every 'upgrade' listener: it proxied the
    // handshakes the guards below had already refused. Upgrades reach ttyd
    // only through terminalProxy.upgrade(), called by that listener.
    ws: false,
    // Explicitly strip /terminal prefix for WebSocket upgrades
    // While v3 strips mount points for HTTP, WebSocket upgrades need explicit rewrite
    pathRewrite: {
        '^/terminal': '' // Remove /terminal prefix
    },
    on: {
        error: (err, req, res) => handleProxyError(err, req, res),
    },
    // Not bare `console`: see createProxyLogger in proxy-error.js.
    logger: createProxyLogger(console)
});

app.use('/terminal', terminalProxy);

// Serve static files (HTML interface) - MUST be after API routes.
//
// setHeaders is load-bearing, not a tweak. express.static's default
// `Cache-Control: public, max-age=0` only invites revalidation; Safari
// declined it and served a user 2.7.0's terminal-mouse.js against 2.7.1's
// index.html for a whole release. See cache-policy.js for why bumping
// CACHE_NAME in sw.js does not cover this.
app.use(express.static(path.join(__dirname, 'public'), {
    setHeaders: (res, filePath) => {
        res.setHeader('Cache-Control', cacheControlFor(filePath));
    }
}));

// Upload error handling. errorResponseFor decides client-vs-server fault;
// see http-guards.js for why that is not just `instanceof MulterError`.
app.use((err, req, res, next) => {
    if (!err) return next();

    const { status, body } = errorResponseFor(err);
    console.error(`Upload error (${status}):`, err.message);
    return res.status(status).json(body);
});

// Create HTTP server and start listening
const server = http.createServer(app);
// Node cuts off a request whose body has not all arrived within
// requestTimeout (default 5 minutes) with a 408. A 25 MB upload on a slow
// mobile link can take longer, and upload_max_mb can be raised, so it is 30
// minutes, or as long as a file at the cap takes at 128 kbit/s, but never
// over 12 hours (uploadRequestTimeoutMs, MAX_REQUEST_TIMEOUT_MS): it is
// server-wide, since Node has no per-route setting, so no request of any
// kind may hold a connection open for longer; the image route keeps a
// shorter bound of its own (imageDeadline, above). headersTimeout (60 s) is
// deliberately left alone, so a client that never finishes its headers is
// still cut off quickly, and uploads have their own idle timeout for a body
// that stops arriving (files-upload.js).
server.requestTimeout = uploadRequestTimeoutMs(uploadLimit);

// The one way a WebSocket reaches ttyd (the proxy is `ws: false`, above).
// Upgrades bypass Express entirely, so both guards have to run here: the
// middleware above never sees them, and browsers apply no CORS to WebSockets.
// Keep this the server's only 'upgrade' listener - a second one runs whatever
// this one refused.
const upgradeGuard = createUpgradeGuard();
server.on('upgrade', (req, socket, head) => {
    if (peerGuard.upgrade(req, socket) && upgradeGuard(req, socket)) {
        terminalProxy.upgrade(req, socket, head);
    }
});

server.listen(PORT, '0.0.0.0', () => {
    console.log(`Claude Terminal Wrapper Service running on port ${PORT}`);
    console.log(`Upload directory: ${UPLOAD_DIR}`);
    console.log(`Files sidebar upload limit: ${uploadLimit / 1024 / 1024} MB`);
    console.log(`ttyd terminal on port: ${TTYD_PORT}`);
    console.log(`Terminal proxy available at /terminal/`);
    console.log(`WebSocket upgrade handler registered`);
    console.log(peerGuard.mode);
});

// Post Claude's login link as an HA notification. start() never rejects; the
// catch is only so a future change cannot turn into an unhandled rejection.
const loginNotifier = loginNotifierFromEnv();
if (loginNotifier) {
    console.log('Login notifier: watching for a Claude Code login link');
    loginNotifier.start().catch((err) => console.log(`Login notifier: ${err.message}`));
}
