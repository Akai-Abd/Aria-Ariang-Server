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

test('filterDeadTrackers matches normalized tracker URLs exactly instead of substrings', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-test-'));
    try {
        const mod = loadServer(tmpDir);
        assert.deepEqual(
            mod.filterDeadTrackers(
                ['udp://good.example:1337/announce', 'udp://good.example:1337', 'UDP://GOOD.EXAMPLE:1337/announce/'],
                ['udp://good.example:1337/announce']
            ),
            ['udp://good.example:1337/announce', 'UDP://GOOD.EXAMPLE:1337/announce/']
        );
    } finally {
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('PUT /api/cloud/destinations rejects blank name/remote and POST /api/add-trackers rejects invalid URLs', async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-test-'));
    const mod = loadServer(tmpDir);
    const server = http.createServer(mod.app);
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));

    try {
        const created = await requestJson(server, 'POST', '/api/cloud/destinations', { name: 'Media', remote: 'gdrive', path: '' });
        assert.equal(created.status, 200);
        const id = created.data.id;

        const blankName = await requestJson(server, 'PUT', `/api/cloud/destinations/${id}`, { name: '   ' });
        assert.equal(blankName.status, 400);
        const blankRemote = await requestJson(server, 'PUT', `/api/cloud/destinations/${id}`, { remote: '' });
        assert.equal(blankRemote.status, 400);

        const badTrackerType = await requestJson(server, 'POST', '/api/add-trackers', { gid: 'abc', trackerUrls: [123] });
        assert.equal(badTrackerType.status, 400);
        const commaTracker = await requestJson(server, 'POST', '/api/add-trackers', { gid: 'abc', trackerUrls: ['udp://a:1,udp://b:2'] });
        assert.equal(commaTracker.status, 400);
    } finally {
        await new Promise((resolve) => server.close(resolve));
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('optional DASHBOARD_USER/DASHBOARD_PASS protects API routes while keeping /api/health open', async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-auth-'));
    let server = null;
    try {
        process.env.DASHBOARD_USER = 'ops';
        process.env.DASHBOARD_PASS = 's3cr3t!';
        const mod = loadServer(tmpDir);
        server = http.createServer(mod.app);
        await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));

        const health = await requestJson(server, 'GET', '/api/health');
        assert.equal(health.status, 200);

        const unauth = await requestJson(server, 'GET', '/api/cloud/rclone-config');
        assert.equal(unauth.status, 401);

        const authed = await new Promise((resolve, reject) => {
            const addr = server.address();
            const token = Buffer.from('ops:s3cr3t!').toString('base64');
            const req = http.request({
                hostname: '127.0.0.1',
                port: addr.port,
                path: '/api/cloud/rclone-config',
                method: 'GET',
                headers: { Authorization: `Basic ${token}` }
            }, (res) => {
                let raw = '';
                res.on('data', (c) => { raw += c; });
                res.on('end', () => resolve({ status: res.statusCode, data: JSON.parse(raw) }));
            });
            req.on('error', reject);
            req.end();
        });
        assert.equal(authed.status, 200);
        assert.equal(authed.data.success, true);
    } finally {
        delete process.env.DASHBOARD_USER;
        delete process.env.DASHBOARD_PASS;
        if (server) await new Promise((resolve) => server.close(resolve));
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('checkServiceHealth rejects 5xx and log truncation reads bytes written after truncate', async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-health-'));
    const mod = loadServer(tmpDir);
    assert.equal(typeof mod.isHttpHealthy, 'function', 'server.js should export isHttpHealthy');
    assert.equal(mod.isHttpHealthy(200), true);
    assert.equal(mod.isHttpHealthy(401), true);
    assert.equal(mod.isHttpHealthy(500), false);
    assert.equal(mod.isHttpHealthy(502), false);

    assert.equal(typeof mod.computeNextLogStart, 'function', 'server.js should export computeNextLogStart');
    assert.equal(mod.computeNextLogStart(100, 150), 100);
    assert.equal(mod.computeNextLogStart(1000, 42), 0);
    assert.equal(mod.computeNextLogStart(1000, 0), null);
    fs.rmSync(tmpDir, { recursive: true, force: true });
});

test('GET /api/tracker-health diffs Aria2 loaded trackers against NewTrackon stable list', async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-trackers-'));
    const loadedTrackers = [
        'udp://good.example:1337/announce',
        'UDP://GOOD.EXAMPLE:1337/announce/',
        'udp://dead.example:6969/announce',
        'http://also-dead.example:80/announce'
    ];
    let stableTrackers = ['udp://good.example:1337/announce', 'udp://other-stable.example:6969/announce'];
    let trackonStatus = 200;

    const mockAria2 = http.createServer((req, res) => {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({
            jsonrpc: '2.0',
            id: 'nexly',
            result: { 'bt-tracker': loadedTrackers.join(',') }
        }));
    });
    const mockTrackon = http.createServer((req, res) => {
        res.writeHead(trackonStatus, { 'Content-Type': 'text/plain' });
        res.end(trackonStatus === 200 ? stableTrackers.join('\n') : 'error');
    });

    await new Promise((resolve) => mockAria2.listen(0, '127.0.0.1', resolve));
    await new Promise((resolve) => mockTrackon.listen(0, '127.0.0.1', resolve));

    process.env.ARIA2_URL = `http://127.0.0.1:${mockAria2.address().port}/jsonrpc`;
    process.env.NEWTRACKON_URL = `http://127.0.0.1:${mockTrackon.address().port}/api/stable`;

    const mod = loadServer(tmpDir);
    const server = http.createServer(mod.app);
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));

    try {
        const res = await requestJson(server, 'GET', '/api/tracker-health?refresh=true');
        assert.equal(res.status, 200);
        assert.equal(res.data.working, 1);
        assert.equal(res.data.dead, 2);
        assert.equal(res.data.loaded, 3);
        assert.equal(res.data.stableApi, 2);
        assert.deepEqual(res.data.trackers.working, ['udp://good.example:1337/announce']);
        assert.deepEqual(res.data.trackers.dead, [
            'udp://dead.example:6969/announce',
            'http://also-dead.example:80/announce'
        ]);
        assert.deepEqual(res.data.trackers.unknown, []);

        // When NewTrackon fails and cache is empty (fresh server), classify loaded trackers as unknown (not dead)
        trackonStatus = 500;
        const freshDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-trackers-down-'));
        try {
            const modDown = loadServer(freshDir);
            const serverDown = http.createServer(modDown.app);
            await new Promise((resolve) => serverDown.listen(0, '127.0.0.1', resolve));
            try {
                const downRes = await requestJson(serverDown, 'GET', '/api/tracker-health?refresh=true');
                assert.equal(downRes.status, 200);
                assert.equal(downRes.data.working, 0);
                assert.equal(downRes.data.dead, 0);
                assert.equal(downRes.data.loaded, 3);
                assert.equal(downRes.data.trackers.unknown.length, 3);
            } finally {
                await new Promise((resolve) => serverDown.close(resolve));
            }
        } finally {
            fs.rmSync(freshDir, { recursive: true, force: true });
        }
    } finally {
        delete process.env.ARIA2_URL;
        delete process.env.NEWTRACKON_URL;
        await new Promise((resolve) => server.close(resolve));
        await new Promise((resolve) => mockAria2.close(resolve));
        await new Promise((resolve) => mockTrackon.close(resolve));
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('ops routes support queue, quota, history, tasks, and maintenance safely', async () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-ops-int-'));
    const dataDir = path.join(tmpDir, 'data');
    const stateDir = path.join(tmpDir, 'state');
    fs.mkdirSync(dataDir, { recursive: true });
    fs.mkdirSync(stateDir, { recursive: true });
    fs.writeFileSync(path.join(dataDir, 'stranded.bin'), 'hello world');
    fs.writeFileSync(path.join(stateDir, 'aria2.conf'), 'rpc-secret=supersecret\nbt-tracker=udp://x:1\nmax-tries=0\n');
    fs.writeFileSync(path.join(stateDir, 'backup.log'), 'Mon [BACKUP] Backup complete.\n');
    fs.writeFileSync(path.join(stateDir, 'tracker.log'), 'Mon [INFO] BT trackers successfully added to Aria2 !\n');
    fs.writeFileSync(path.join(stateDir, 'history.jsonl'), JSON.stringify({
        timestamp: new Date().toISOString(),
        name: 'movie.mkv',
        relPath: 'movie.mkv',
        bytes: 2048,
        durationSec: 2,
        avgBps: 1024,
        destination: 'gdrive:media',
        status: 'success',
        error: ''
    }) + '\n');

    const ariaCalls = [];
    const mockAria2 = http.createServer((req, res) => {
        let body = '';
        req.on('data', (c) => { body += c; });
        req.on('end', () => {
            const payload = JSON.parse(body || '{}');
            ariaCalls.push(payload.method);
            res.writeHead(200, { 'Content-Type': 'application/json' });
            if (payload.method === 'aria2.tellActive') {
                return res.end(JSON.stringify({
                    result: [
                        { gid: 'g1', status: 'active', totalLength: '100', completedLength: '50', downloadSpeed: '10', uploadSpeed: '0', files: [{ path: '/downloads/active.mkv' }] },
                        { gid: 'g-meta', status: 'active', totalLength: '0', completedLength: '0', downloadSpeed: '0', uploadSpeed: '0', files: [] }
                    ]
                }));
            }
            if (payload.method === 'aria2.tellWaiting') {
                return res.end(JSON.stringify({ result: [] }));
            }
            if (payload.method === 'aria2.tellStopped') {
                return res.end(JSON.stringify({ result: [] }));
            }
            if (payload.method === 'aria2.addUri') {
                return res.end(JSON.stringify({ result: 'g-new' }));
            }
            return res.end(JSON.stringify({ result: 'OK' }));
        });
    });

    const mockRclone = http.createServer((req, res) => {
        let body = '';
        req.on('data', (c) => { body += c; });
        req.on('end', () => {
            res.writeHead(200, { 'Content-Type': 'application/json' });
            if (req.url === '/operations/about') {
                return res.end(JSON.stringify({ total: 1000, used: 920, free: 80 }));
            }
            if (req.url === '/operations/copyfile' || req.url === '/sync/copy') {
                return res.end(JSON.stringify({ jobid: 501 }));
            }
            if (req.url === '/operations/list') {
                return res.end(JSON.stringify({ list: [{ Name: 'aria2.conf.sanitized', IsDir: false }] }));
            }
            if (req.url === '/job/status') {
                return res.end(JSON.stringify({ finished: true, success: true }));
            }
            return res.end(JSON.stringify({}));
        });
    });

    const mockTrackon = http.createServer((req, res) => {
        res.writeHead(200, { 'Content-Type': 'text/plain' });
        res.end('udp://good.example:1337/announce\n');
    });

    await new Promise((r) => mockAria2.listen(0, '127.0.0.1', r));
    await new Promise((r) => mockRclone.listen(0, '127.0.0.1', r));
    await new Promise((r) => mockTrackon.listen(0, '127.0.0.1', r));

    process.env.ARIA2_URL = `http://127.0.0.1:${mockAria2.address().port}/jsonrpc`;
    process.env.RCLONE_URL = `http://127.0.0.1:${mockRclone.address().port}`;
    process.env.NEWTRACKON_URL = `http://127.0.0.1:${mockTrackon.address().port}/api/stable`;
    process.env.DISK_PATH = dataDir;
    process.env.ARIA2_STATE_DIR = stateDir;

    const mod = loadServer(tmpDir);
    fs.writeFileSync(process.env.CLOUD_DEST_FILE, JSON.stringify({
        destinations: [{ id: 'gd1', name: 'GDrive', remote: 'gdrive', path: 'media', enabled: true }]
    }));
    const server = http.createServer(mod.app);
    await new Promise((r) => server.listen(0, '127.0.0.1', r));

    try {
        // 1. Upload queue detects stranded.bin and blocks traversal delete
        const queueRes = await requestJson(server, 'GET', '/api/uploads/queue');
        assert.equal(queueRes.status, 200);
        assert.equal(queueRes.data.items.some((i) => i.relPath === 'stranded.bin'), true);

        const badDel = await requestJson(server, 'DELETE', '/api/uploads/stranded', { relPath: '../escape' });
        assert.equal(badDel.status, 400);

        // 2. Cloud quota returns 92% warning
        const quotaRes = await requestJson(server, 'GET', '/api/cloud/quota?refresh=true');
        assert.equal(quotaRes.status, 200);
        assert.equal(quotaRes.data.quotas[0].usedPercent, 92);
        assert.equal(quotaRes.data.quotas[0].warning, true);

        // 3. History ledger returns totals & remote stats
        const histRes = await requestJson(server, 'GET', '/api/history');
        assert.equal(histRes.status, 200);
        assert.equal(histRes.data.totals.allTimeBytes, 2048);
        assert.equal(histRes.data.byRemote['gdrive:media'].successRate, 100);

        // 4. Task list + addUri validation + pause action + indeterminate progress (-1) and gid
        assert.equal(mod.computeTaskProgress('0', '0'), -1);
        assert.equal(mod.computeTaskProgress(undefined, undefined), -1);
        assert.equal(mod.computeTaskProgress('abc', 'bad'), -1);
        assert.equal(mod.computeTaskProgress('150', '100'), 100);

        const tasksRes = await requestJson(server, 'GET', '/api/tasks');
        assert.equal(tasksRes.status, 200);
        assert.equal(tasksRes.data.active[0].gid, 'g1');
        assert.equal(tasksRes.data.active[0].progress, 50);
        assert.equal(tasksRes.data.active[1].gid, 'g-meta');
        assert.equal(tasksRes.data.active[1].progress, -1);

        const stats = await mod.fetchStats();
        assert.equal(stats.activeTransfers.downloads.length, 2);
        assert.equal(stats.activeTransfers.downloads[0].gid, 'g1');
        assert.equal(stats.activeTransfers.downloads[0].progress, 50);
        assert.equal(stats.activeTransfers.downloads[1].gid, 'g-meta');
        assert.equal(stats.activeTransfers.downloads[1].progress, -1);
        const badUri = await requestJson(server, 'POST', '/api/tasks/add', { uri: 'javascript:alert(1)' });
        assert.equal(badUri.status, 400);
        const addRes = await requestJson(server, 'POST', '/api/tasks/add', { uri: 'magnet:?xt=urn:btih:12345' });
        assert.equal(addRes.status, 200);
        assert.equal(addRes.data.gid, 'g-new');
        const pauseRes = await requestJson(server, 'POST', '/api/tasks/pause', { gid: 'g1' });
        assert.equal(pauseRes.status, 200);
        assert.equal(ariaCalls.includes('aria2.pause'), true);

        // 5. Maintenance status + backup + trackers refresh
        const maintRes = await requestJson(server, 'GET', '/api/maintenance/status');
        assert.equal(maintRes.status, 200);
        assert.equal(maintRes.data.backup.ok, true);
        const bkpRes = await requestJson(server, 'POST', '/api/maintenance/backup');
        assert.equal(bkpRes.status, 200);
        assert.equal(bkpRes.data.success, true);
        const trkRes = await requestJson(server, 'POST', '/api/maintenance/trackers');
        assert.equal(trkRes.status, 200);
        assert.equal(trkRes.data.count, 1);
    } finally {
        delete process.env.ARIA2_URL;
        delete process.env.RCLONE_URL;
        delete process.env.NEWTRACKON_URL;
        delete process.env.DISK_PATH;
        delete process.env.ARIA2_STATE_DIR;
        await new Promise((r) => server.close(r));
        await new Promise((r) => mockAria2.close(r));
        await new Promise((r) => mockRclone.close(r));
        await new Promise((r) => mockTrackon.close(r));
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});
