const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const {
    resolveSafeDataPath,
    readUploadQueue,
    writeUploadQueue,
    readHistoryEntries,
    appendHistoryEntry,
    summarizeHistory,
    parseLastLogStatus
} = require('../lib/state');

const {
    scanStrandedItems,
    createDiskGuard,
    createQuotaFetcher
} = require('../lib/ops');

const {
    selectSnapshotsToPrune
} = require('../lib/backup');

test('resolveSafeDataPath accepts normal nested paths and rejects traversal and symlinks outside root', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-safe-'));
    const dataRoot = path.join(tmpDir, 'data');
    const outsideDir = path.join(tmpDir, 'outside');
    fs.mkdirSync(path.join(dataRoot, 'movies'), { recursive: true });
    fs.mkdirSync(outsideDir, { recursive: true });
    fs.writeFileSync(path.join(dataRoot, 'movies', 'ok.mkv'), 'ok');
    fs.writeFileSync(path.join(outsideDir, 'secret.txt'), 'nope');
    fs.symlinkSync(path.join(outsideDir, 'secret.txt'), path.join(dataRoot, 'escape.txt'));

    try {
        const valid = resolveSafeDataPath(dataRoot, 'movies/ok.mkv');
        assert.equal(valid, path.join(fs.realpathSync(dataRoot), 'movies', 'ok.mkv'));

        assert.equal(resolveSafeDataPath(dataRoot, ''), null);
        assert.equal(resolveSafeDataPath(dataRoot, '.'), null);
        assert.equal(resolveSafeDataPath(dataRoot, '../outside/secret.txt'), null);
        assert.equal(resolveSafeDataPath(dataRoot, 'movies/../../outside/secret.txt'), null);
        assert.equal(resolveSafeDataPath(dataRoot, '/etc/passwd'), null);
        assert.equal(resolveSafeDataPath(dataRoot, '.aria2-backup.abc'), null);
        assert.equal(resolveSafeDataPath(dataRoot, 'escape.txt'), null);
    } finally {
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('readUploadQueue and readHistoryEntries tolerate corrupt or missing files', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-corrupt-'));
    const queueFile = path.join(tmpDir, 'upload-queue.json');
    const historyFile = path.join(tmpDir, 'history.jsonl');
    try {
        assert.deepEqual(readUploadQueue(queueFile), { items: [] });
        fs.writeFileSync(queueFile, '{not valid json');
        assert.deepEqual(readUploadQueue(queueFile), { items: [] });

        writeUploadQueue(queueFile, { items: [{ relPath: 'a.bin', name: 'a.bin', failedDests: ['gdrive:'] }] });
        assert.equal(readUploadQueue(queueFile).items.length, 1);

        fs.writeFileSync(historyFile, '{"status":"success","bytes":100,"destination":"gdrive:","timestamp":"2026-12-22T00:00:00Z"}\n{broken\n');
        const entries = readHistoryEntries(historyFile);
        assert.equal(entries.length, 1);
        assert.equal(entries[0].bytes, 100);
    } finally {
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('summarizeHistory computes 24h, 7d, all-time totals and per-remote success rate', () => {
    const now = Date.parse('2026-12-22T12:00:00Z');
    const entries = [
        { timestamp: '2026-12-22T10:00:00Z', bytes: 1000, durationSec: 10, destination: 'gdrive:media', status: 'success' },
        { timestamp: '2026-12-22T08:00:00Z', bytes: 500, durationSec: 5, destination: 'gdrive:media', status: 'failed' },
        { timestamp: '2026-12-18T12:00:00Z', bytes: 2000, durationSec: 20, destination: 'onedrive:', status: 'success' },
        { timestamp: '2026-12-01T12:00:00Z', bytes: 4000, durationSec: 40, destination: 'onedrive:', status: 'success' }
    ];
    const summary = summarizeHistory(entries, now);
    assert.equal(summary.totals.last24hBytes, 1000);
    assert.equal(summary.totals.last7dBytes, 3000);
    assert.equal(summary.totals.allTimeBytes, 7000);
    assert.equal(summary.totals.successCount, 3);
    assert.equal(summary.totals.failedCount, 1);
    assert.equal(summary.byRemote['gdrive:media'].successRate, 50);
    assert.equal(summary.byRemote['onedrive:'].successRate, 100);
});

test('scanStrandedItems merges queue items, skips dotfiles and active downloads/uploads', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-strand-'));
    const dlDir = path.join(tmpDir, 'dl');
    fs.mkdirSync(path.join(dlDir, 'movies'), { recursive: true });
    fs.writeFileSync(path.join(dlDir, 'stuck.bin'), '12345');
    fs.writeFileSync(path.join(dlDir, 'downloading.bin'), '123');
    fs.writeFileSync(path.join(dlDir, 'downloading.bin.aria2'), 'ctl');
    fs.writeFileSync(path.join(dlDir, 'uploading.bin'), '999');
    fs.writeFileSync(path.join(dlDir, '.hidden'), 'skip');
    fs.writeFileSync(path.join(dlDir, 'movies', 'queued.mkv'), 'abcdef');

    try {
        const items = scanStrandedItems({
            dataDir: dlDir,
            queueItems: [{ relPath: 'movies/queued.mkv', name: 'queued.mkv', failedDests: ['gdrive:media'], lastError: 'timeout', attempts: 2 }],
            activeNames: new Set(['uploading.bin'])
        });
        const names = items.map((i) => i.relPath).sort();
        assert.deepEqual(names, ['movies/queued.mkv', 'stuck.bin']);
        const queued = items.find((i) => i.relPath === 'movies/queued.mkv');
        assert.equal(queued.attempts, 2);
        assert.equal(queued.lastError, 'timeout');
        const stuck = items.find((i) => i.relPath === 'stuck.bin');
        assert.equal(stuck.status, 'stranded');
    } finally {
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});

test('diskGuard pauses below threshold, uses hysteresis on auto-resume, and respects manual pause', async () => {
    let calls = [];
    const mockAria2 = async (method) => {
        calls.push(method);
        return { result: 'OK' };
    };
    const guard = createDiskGuard({
        minFreeGb: 2,
        autoResume: true,
        hysteresisGb: 0.5,
        callAria2: mockAria2
    });

    // Healthy disk
    let state = await guard.evaluate(3.0 * 1024 ** 3);
    assert.equal(state.pausedByGuard, false);
    assert.deepEqual(calls, []);

    // Drop below 2 GB -> pauses Aria2
    state = await guard.evaluate(1.5 * 1024 ** 3);
    assert.equal(state.pausedByGuard, true);
    assert.deepEqual(calls, ['pauseAll']);

    // Recover to 2.2 GB (inside hysteresis zone < 2.5 GB) -> stays paused
    state = await guard.evaluate(2.2 * 1024 ** 3);
    assert.equal(state.pausedByGuard, true);
    assert.deepEqual(calls, ['pauseAll']);

    // Recover to 2.6 GB -> auto-resumes Aria2
    state = await guard.evaluate(2.6 * 1024 ** 3);
    assert.equal(state.pausedByGuard, false);
    assert.deepEqual(calls, ['pauseAll', 'unpauseAll']);

    // If user manually paused (pausedByGuard is false), recovering disk never calls unpauseAll
    calls = [];
    state = await guard.evaluate(5.0 * 1024 ** 3);
    assert.deepEqual(calls, []);
});

test('quotaFetcher caches results, flags >90% warning, and handles unsupported remotes cleanly', async () => {
    let rcloneCalls = 0;
    const fetcher = createQuotaFetcher({
        ttlMs: 600000,
        callRclone: async (endpoint, body) => {
            rcloneCalls++;
            if (body.fs === 'gdrive:') {
                return { total: 1000, used: 950, free: 50 };
            }
            return null; // unsupported remote
        }
    });

    const dests = [
        { id: '1', name: 'GDrive', remote: 'gdrive', path: '', enabled: true },
        { id: '2', name: 'S3', remote: 's3', path: 'bucket', enabled: true },
        { id: '3', name: 'Disabled', remote: 'box', path: '', enabled: false }
    ];

    const first = await fetcher.getQuotas(dests, false);
    assert.equal(first.length, 2);
    assert.equal(first[0].supported, true);
    assert.equal(first[0].usedPercent, 95);
    assert.equal(first[0].warning, true);
    assert.equal(first[1].supported, false);
    assert.equal(rcloneCalls, 2);

    // Second call uses cache
    await fetcher.getQuotas(dests, false);
    assert.equal(rcloneCalls, 2);

    // Force refresh bypasses cache
    await fetcher.getQuotas(dests, true);
    assert.equal(rcloneCalls, 4);
});

test('selectSnapshotsToPrune selects only YYYYMMDD folders older than cutoff', () => {
    const entries = [
        { Name: '20200101', IsDir: true },
        { Name: '20261215', IsDir: true },
        { Name: '20261221', IsDir: true },
        { Name: 'manual-keep', IsDir: true },
        { Name: '20200102', IsDir: false }
    ];
    const toPrune = selectSnapshotsToPrune(entries, 14, new Date('2026-12-22T00:00:00Z'));
    assert.deepEqual(toPrune, ['20200101']);
});

test('appendHistoryEntry writes valid JSONL and parseLastLogStatus extracts last status line', () => {
    const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'nexly-logstat-'));
    const historyFile = path.join(tmpDir, 'history.jsonl');
    const backupLog = path.join(tmpDir, 'backup.log');
    try {
        appendHistoryEntry(historyFile, { name: 'test.mkv', bytes: 512, destination: 'gdrive:', status: 'success' });
        const lines = readHistoryEntries(historyFile);
        assert.equal(lines.length, 1);
        assert.equal(lines[0].name, 'test.mkv');

        fs.writeFileSync(backupLog, 'Mon [BACKUP] Starting...\nMon [BACKUP] Backup complete.\n');
        const st = parseLastLogStatus(backupLog);
        assert.equal(st.ok, true);
        assert.match(st.lastLine, /Backup complete/);
    } finally {
        fs.rmSync(tmpDir, { recursive: true, force: true });
    }
});
