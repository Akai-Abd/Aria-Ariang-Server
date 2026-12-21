const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const MAX_HISTORY_BYTES = 1024 * 1024; // 1 MB

function atomicWriteFile(filePath, content, mode) {
    const dir = path.dirname(filePath);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
    const opts = mode !== undefined ? { encoding: 'utf8', mode } : 'utf8';
    const tmpFile = `${filePath}.tmp-${process.pid}-${Date.now()}-${crypto.randomBytes(4).toString('hex')}`;
    let tmpCreated = false;
    try {
        fs.writeFileSync(tmpFile, content, opts);
        tmpCreated = true;
        fs.renameSync(tmpFile, filePath);
    } catch (err) {
        if (tmpCreated) {
            try { fs.unlinkSync(tmpFile); } catch (_) { /* best-effort cleanup */ }
        }
        // Single-file Docker bind mounts live in a root-owned dir (EACCES) and reject rename (EBUSY).
        if (['EACCES', 'EPERM', 'EROFS', 'EBUSY'].includes(err && err.code) && fs.existsSync(filePath)) {
            fs.writeFileSync(filePath, content, opts);
            return;
        }
        throw err;
    }
}

function resolveSafeDataPath(dataRoot, relPath) {
    if (typeof relPath !== 'string') return null;
    const cleaned = relPath.replace(/\\/g, '/').trim().replace(/\/+$/, '');
    if (!cleaned || cleaned.includes('\0') || cleaned.startsWith('/')) return null;

    const segments = cleaned.split('/');
    if (segments.some((seg) => !seg || seg === '.' || seg === '..' || seg.startsWith('.'))) {
        return null;
    }

    let realRoot;
    try {
        realRoot = fs.realpathSync(dataRoot);
    } catch (_) {
        return null;
    }

    const candidate = path.resolve(realRoot, cleaned);
    if (candidate !== realRoot && !candidate.startsWith(realRoot + path.sep)) {
        return null;
    }

    if (fs.existsSync(candidate)) {
        try {
            const realCandidate = fs.realpathSync(candidate);
            if (!realCandidate.startsWith(realRoot + path.sep)) {
                return null;
            }
            return realCandidate;
        } catch (_) {
            return null;
        }
    }

    return candidate;
}

function readUploadQueue(queueFile) {
    try {
        if (!queueFile || !fs.existsSync(queueFile)) return { items: [] };
        const raw = fs.readFileSync(queueFile, 'utf8').trim();
        if (!raw) return { items: [] };
        const parsed = JSON.parse(raw);
        if (!parsed || !Array.isArray(parsed.items)) return { items: [] };
        return { items: parsed.items };
    } catch (_) {
        return { items: [] };
    }
}

function writeUploadQueue(queueFile, data) {
    const payload = { items: Array.isArray(data?.items) ? data.items : [] };
    atomicWriteFile(queueFile, JSON.stringify(payload, null, 2), 0o600);
}

function removeQueueEntry(queueFile, relPath) {
    const queue = readUploadQueue(queueFile);
    const next = queue.items.filter((item) => item.relPath !== relPath);
    if (next.length !== queue.items.length) {
        writeUploadQueue(queueFile, { items: next });
    }
    return next;
}

function readHistoryEntries(historyFile, limit = 500) {
    try {
        if (!historyFile || !fs.existsSync(historyFile)) return [];
        const raw = fs.readFileSync(historyFile, 'utf8');
        const entries = [];
        for (const line of raw.split('\n')) {
            const trimmed = line.trim();
            if (!trimmed) continue;
            try {
                const parsed = JSON.parse(trimmed);
                if (parsed && typeof parsed === 'object') entries.push(parsed);
            } catch (_) {
                // Skip malformed lines cleanly
            }
        }
        return limit > 0 ? entries.slice(-limit) : entries;
    } catch (_) {
        return [];
    }
}

function appendHistoryEntry(historyFile, entry) {
    if (!historyFile) return;
    const dir = path.dirname(historyFile);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });

    try {
        if (fs.existsSync(historyFile) && fs.statSync(historyFile).size > MAX_HISTORY_BYTES) {
            const kept = fs.readFileSync(historyFile, 'utf8').split('\n').filter(Boolean).slice(-500);
            atomicWriteFile(historyFile, kept.length ? kept.join('\n') + '\n' : '', 0o600);
        }
    } catch (_) { /* continue best effort */ }

    const record = {
        timestamp: entry.timestamp || new Date().toISOString(),
        name: String(entry.name || ''),
        relPath: String(entry.relPath || entry.name || ''),
        bytes: Number(entry.bytes) || 0,
        durationSec: Number(entry.durationSec) || 0,
        avgBps: Number(entry.avgBps) || 0,
        destination: String(entry.destination || ''),
        status: entry.status === 'success' ? 'success' : 'failed',
        error: String(entry.error || '')
    };
    fs.appendFileSync(historyFile, JSON.stringify(record) + '\n', { encoding: 'utf8', mode: 0o600 });
}

function summarizeHistory(entries, nowMs = Date.now()) {
    const dayMs = 24 * 60 * 60 * 1000;
    const weekMs = 7 * dayMs;
    const totals = {
        last24hBytes: 0,
        last7dBytes: 0,
        allTimeBytes: 0,
        successCount: 0,
        failedCount: 0
    };
    const byRemote = {};

    for (const entry of Array.isArray(entries) ? entries : []) {
        const bytes = Number(entry.bytes) || 0;
        const ts = Date.parse(entry.timestamp || '');
        const isSuccess = entry.status === 'success';
        const remote = String(entry.destination || 'unknown');

        if (!byRemote[remote]) {
            byRemote[remote] = { success: 0, failed: 0, bytes: 0, successRate: 0 };
        }

        if (isSuccess) {
            totals.successCount++;
            totals.allTimeBytes += bytes;
            byRemote[remote].success++;
            byRemote[remote].bytes += bytes;
            if (Number.isFinite(ts)) {
                const age = nowMs - ts;
                if (age >= 0 && age <= dayMs) totals.last24hBytes += bytes;
                if (age >= 0 && age <= weekMs) totals.last7dBytes += bytes;
            }
        } else {
            totals.failedCount++;
            byRemote[remote].failed++;
        }
    }

    for (const key of Object.keys(byRemote)) {
        const r = byRemote[key];
        const total = r.success + r.failed;
        r.successRate = total > 0 ? Math.round((r.success / total) * 100) : 0;
    }

    return { totals, byRemote };
}

function parseLastLogStatus(logFile) {
    try {
        if (!logFile || !fs.existsSync(logFile)) {
            return { exists: false, ok: null, lastLine: '', updatedAt: null };
        }
        const stat = fs.statSync(logFile);
        const content = fs.readFileSync(logFile, 'utf8');
        const lines = content
            .split('\n')
            .map((l) => l.replace(/(?:\x1b|\\e)\[[0-9;]*[a-zA-Z]/g, '').trim())
            .filter(Boolean);
        const lastLine = lines[lines.length - 1] || '';
        const hasError = /\b(ERROR|FAILED|FAILURE)\b/i.test(lastLine);
        return {
            exists: true,
            ok: lastLine ? !hasError : null,
            lastLine,
            updatedAt: stat.mtime.toISOString()
        };
    } catch (_) {
        return { exists: false, ok: null, lastLine: '', updatedAt: null };
    }
}

module.exports = {
    atomicWriteFile,
    resolveSafeDataPath,
    readUploadQueue,
    writeUploadQueue,
    removeQueueEntry,
    readHistoryEntries,
    appendHistoryEntry,
    summarizeHistory,
    parseLastLogStatus
};
