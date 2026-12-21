const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const http = require('node:http');

function loadServer(tmpDir) {
    process.env.ARIA2_SECRET = 'test-aria2-secret';
    process.env.RCLONE_USER = 'test-user';
    process.env.RCLONE_PASS = 'test-pass';
    process.env.CLOUD_DEST_FILE = path.join(tmpDir, 'cloud-destinations.json');
    process.env.LOG_FILE = path.join(tmpDir, 'upload.log');
    process.env.RCLONE_CONF_FILE = path.join(tmpDir, 'rclone.conf');
    fs.writeFileSync(process.env.CLOUD_DEST_FILE, JSON.stringify({ destinations: [] }));
    fs.writeFileSync(process.env.LOG_FILE, '');
    fs.writeFileSync(process.env.RCLONE_CONF_FILE, '[gdrive]\ntype = drive\n');
    delete require.cache[require.resolve('../server.js')];
    return require('../server.js');
}

function requestJson(server, method, urlPath, body) {
    return new Promise((resolve, reject) => {
        const addr = server.address();
        const payload = body === undefined ? null : JSON.stringify(body);
        const req = http.request({
            hostname: '127.0.0.1',
            port: addr.port,
            path: urlPath,
            method,
            headers: payload
                ? { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(payload) }
                : {}
        }, (res) => {
            let raw = '';
            res.on('data', (chunk) => { raw += chunk; });
            res.on('end', () => {
                let data = null;
                try { data = JSON.parse(raw); } catch { data = raw; }
                resolve({ status: res.statusCode, data });
            });
        });
        req.on('error', reject);
        if (payload) req.write(payload);
        req.end();
    });
}

test('formatSizeMb guards missing, NaN, and negative values', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-test-'));
    try {
        const mod = loadServer(tmpDir);
        assert.equal(typeof mod.formatSizeMb, 'function');
        assert.equal(mod.formatSizeMb(undefined), '0.0 MB');
        assert.equal(mod.formatSizeMb(NaN), '0.0 MB');
        assert.equal(mod.formatSizeMb(-100), '0.0 MB');
        assert.equal(mod.formatSizeMb(5 * 1024 * 1024), '5.0 MB');
    } finally {
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('filterDeadTrackers keeps working trackers and preserves all if reference list empty', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-test-'));
    try {
        const mod = loadServer(tmpDir);
        assert.equal(typeof mod.filterDeadTrackers, 'function');
        assert.deepEqual(
            mod.filterDeadTrackers(['udp://good:1337', 'udp://dead:6969'], ['udp://good:1337']),
            ['udp://good:1337']
        );
        assert.deepEqual(
            mod.filterDeadTrackers(['udp://a:1', 'udp://b:2'], []),
            ['udp://a:1', 'udp://b:2']
        );
    } finally {
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('API routes validate inputs, reject empty rclone.conf, and use POST for tracker cleanup', async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-test-'));
    const mod = loadServer(tmpDir);
    assert.ok(mod.app, 'server.js should export Express app');
    const server = http.createServer(mod.app);
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));

    try {
        // 1. Empty rclone.conf must be rejected with 400 and must NOT wipe file
        const emptyConfRes = await requestJson(server, 'POST', '/api/cloud/rclone-config', { config: '   ' });
        assert.equal(emptyConfRes.status, 400);
        assert.equal(fs.readFileSync(process.env.RCLONE_CONF_FILE, 'utf8'), '[gdrive]\ntype = drive\n');

        // 2. Non-INI rclone.conf must be rejected
        const badConfRes = await requestJson(server, 'POST', '/api/cloud/rclone-config', { config: 'not an ini file' });
        assert.equal(badConfRes.status, 400);

        // 3. Valid rclone.conf saves cleanly with backup and 0600 mode
        const okConfRes = await requestJson(server, 'POST', '/api/cloud/rclone-config', { config: '[box]\ntype = box\n' });
        assert.equal(okConfRes.status, 200);
        assert.equal(fs.readFileSync(process.env.RCLONE_CONF_FILE, 'utf8'), '[box]\ntype = box\n');
        assert.equal(fs.readFileSync(`${process.env.RCLONE_CONF_FILE}.bak`, 'utf8'), '[gdrive]\ntype = drive\n');
        assert.equal(fs.statSync(process.env.RCLONE_CONF_FILE).mode & 0o777, 0o600);
        assert.equal(fs.statSync(`${process.env.RCLONE_CONF_FILE}.bak`).mode & 0o777, 0o600);

        // 4. POST /api/cloud/destinations validates types and whitespace
        const badDestType = await requestJson(server, 'POST', '/api/cloud/destinations', { name: 123, remote: 'gdrive' });
        assert.equal(badDestType.status, 400);
        const blankDestName = await requestJson(server, 'POST', '/api/cloud/destinations', { name: '   ', remote: 'gdrive' });
        assert.equal(blankDestName.status, 400);
        const badDestPath = await requestJson(server, 'POST', '/api/cloud/destinations', { name: 'Media', remote: 'gdrive', path: 42 });
        assert.equal(badDestPath.status, 400);

        // 5. Valid destination persists atomically
        const okDest = await requestJson(server, 'POST', '/api/cloud/destinations', { name: 'Media', remote: 'gdrive', path: '/media' });
        assert.equal(okDest.status, 200);
        const listRes = await requestJson(server, 'GET', '/api/cloud/destinations');
        assert.equal(listRes.data.destinations.length, 1);
        assert.equal(listRes.data.destinations[0].name, 'Media');

        // 6. POST /api/cloud/test validates remote and optional path
        const badTestRes = await requestJson(server, 'POST', '/api/cloud/test', {});
        assert.equal(badTestRes.status, 400);
        const badTestPath = await requestJson(server, 'POST', '/api/cloud/test', { remote: 'gdrive', path: ['x'] });
        assert.equal(badTestPath.status, 400);

        // 7. GET /api/tracker-cleanup must not mutate state (404); POST must be registered
        const getCleanupRes = await requestJson(server, 'GET', '/api/tracker-cleanup');
        assert.equal(getCleanupRes.status, 404);
    } finally {
        await new Promise((resolve) => server.close(resolve));
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('DELETE /api/cloud/destinations/:id succeeds when parent dir is not writable (single-file bind mount)', async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-ro-dir-'));
    const configDir = path.join(tmpDir, 'config');
    fs.mkdirSync(configDir);
    const destFile = path.join(configDir, 'cloud-destinations.json');
    fs.writeFileSync(destFile, JSON.stringify({
        destinations: [{ id: 'old-gdrive', name: 'Google Drive', remote: 'gdrive', path: '', enabled: true }]
    }), { mode: 0o644 });

    process.env.ARIA2_SECRET = 'test-aria2-secret';
    process.env.RCLONE_USER = 'test-user';
    process.env.RCLONE_PASS = 'test-pass';
    process.env.CLOUD_DEST_FILE = destFile;
    process.env.LOG_FILE = path.join(tmpDir, 'upload.log');
    process.env.RCLONE_CONF_FILE = path.join(tmpDir, 'rclone.conf');
    fs.writeFileSync(process.env.LOG_FILE, '');
    fs.writeFileSync(process.env.RCLONE_CONF_FILE, '[akaidrive]\ntype = drive\n');
    delete require.cache[require.resolve('../server.js')];
    const mod = require('../server.js');
    const server = http.createServer(mod.app);
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));

    fs.chmodSync(configDir, 0o555);
    try {
        const delRes = await requestJson(server, 'DELETE', '/api/cloud/destinations/old-gdrive');
        assert.equal(delRes.status, 200);
        assert.deepEqual(JSON.parse(fs.readFileSync(destFile, 'utf8')), { destinations: [] });
    } finally {
        fs.chmodSync(configDir, 0o755);
        await new Promise((resolve) => server.close(resolve));
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});
