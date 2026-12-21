const fs = require('fs');
const path = require('path');

function dirHasAria2Control(dirPath, maxDepth = 3) {
    if (maxDepth < 0) return false;
    let entries;
    try {
        entries = fs.readdirSync(dirPath, { withFileTypes: true });
    } catch (_) {
        return false;
    }
    for (const entry of entries) {
        if (entry.name.endsWith('.aria2')) return true;
        if (entry.isDirectory() && !entry.name.startsWith('.')) {
            if (dirHasAria2Control(path.join(dirPath, entry.name), maxDepth - 1)) return true;
        }
    }
    return false;
}

function getEntryBytes(fullPath, isDir) {
    try {
        if (!isDir) return fs.statSync(fullPath).size;
        let total = 0;
        const entries = fs.readdirSync(fullPath, { withFileTypes: true });
        for (const entry of entries) {
            if (entry.name.startsWith('.')) continue;
            total += getEntryBytes(path.join(fullPath, entry.name), entry.isDirectory());
        }
        return total;
    } catch (_) {
        return 0;
    }
}

function scanStrandedItems({ dataDir, queueItems = [], activeNames = new Set() }) {
    const queueMap = new Map();
    for (const item of Array.isArray(queueItems) ? queueItems : []) {
        if (item && typeof item.relPath === 'string' && item.relPath.trim()) {
            queueMap.set(item.relPath.trim(), item);
        }
    }

    const found = new Map();

    // First include any queued items that still exist on disk
    for (const [relPath, qItem] of queueMap.entries()) {
        const fullPath = path.join(dataDir, relPath);
        if (!fs.existsSync(fullPath)) continue;
        let stat;
        try {
            stat = fs.statSync(fullPath);
        } catch (_) {
            continue;
        }
        const isDir = stat.isDirectory();
        found.set(relPath, {
            relPath,
            name: qItem.name || path.basename(relPath),
            isDir,
            bytes: Number(qItem.bytes) || getEntryBytes(fullPath, isDir),
            status: 'failed',
            failedDests: Array.isArray(qItem.failedDests) ? qItem.failedDests : [],
            lastError: String(qItem.lastError || ''),
            attempts: Number(qItem.attempts) || 1,
            updatedAt: qItem.updatedAt || stat.mtime.toISOString()
        });
    }

    // Walk top-level + one subfolder level for non-queued stranded items
    function walk(dir, prefix, depth) {
        let entries;
        try {
            entries = fs.readdirSync(dir, { withFileTypes: true });
        } catch (_) {
            return;
        }
        for (const entry of entries) {
            if (entry.name.startsWith('.') || entry.name.endsWith('.aria2')) continue;
            if (entry.name.endsWith('.torrent')) continue;
            const relPath = prefix ? `${prefix}/${entry.name}` : entry.name;
            const fullPath = path.join(dir, entry.name);

            if (found.has(relPath)) continue;
            if (activeNames.has(relPath) || activeNames.has(entry.name)) continue;
            if (fs.existsSync(`${fullPath}.aria2`)) continue;

            if (entry.isDirectory()) {
                // Skip container directories that already hold a queued item inside them
                const hasQueuedChild = Array.from(found.keys()).some((k) => k.startsWith(relPath + '/'));
                if (hasQueuedChild) continue;
                if (dirHasAria2Control(fullPath)) continue;
                if (depth === 0) {
                    let children = [];
                    try {
                        children = fs.readdirSync(fullPath, { withFileTypes: true }).filter((c) => !c.name.startsWith('.'));
                    } catch (_) {
                        continue;
                    }
                    if (children.length === 0) continue;
                    // If a top-level folder contains files alongside active downloads or queued items, inspect inside
                    const hasActiveChild = children.some((c) =>
                        activeNames.has(`${relPath}/${c.name}`) ||
                        activeNames.has(c.name) ||
                        fs.existsSync(path.join(fullPath, `${c.name}.aria2`))
                    );
                    if (hasActiveChild) {
                        walk(fullPath, relPath, depth + 1);
                        continue;
                    }
                }
                let stat;
                try { stat = fs.statSync(fullPath); } catch (_) { continue; }
                found.set(relPath, {
                    relPath,
                    name: entry.name,
                    isDir: true,
                    bytes: getEntryBytes(fullPath, true),
                    status: 'stranded',
                    failedDests: [],
                    lastError: '',
                    attempts: 0,
                    updatedAt: stat.mtime.toISOString()
                });
            } else if (entry.isFile()) {
                let stat;
                try { stat = fs.statSync(fullPath); } catch (_) { continue; }
                found.set(relPath, {
                    relPath,
                    name: entry.name,
                    isDir: false,
                    bytes: stat.size,
                    status: 'stranded',
                    failedDests: [],
                    lastError: '',
                    attempts: 0,
                    updatedAt: stat.mtime.toISOString()
                });
            }
        }
    }

    if (dataDir && fs.existsSync(dataDir)) {
        walk(dataDir, '', 0);
    }

    return Array.from(found.values()).sort((a, b) => a.relPath.localeCompare(b.relPath));
}

function createDiskGuard({ minFreeGb = 2, autoResume = true, hysteresisGb = 0.5, callAria2 }) {
    const safeMinGb = Number.isFinite(Number(minFreeGb)) && Number(minFreeGb) >= 0 ? Number(minFreeGb) : 2;
    const safeHysteresisGb = Number.isFinite(Number(hysteresisGb)) && Number(hysteresisGb) >= 0 ? Number(hysteresisGb) : 0.5;
    const shouldAutoResume = autoResume !== false && String(autoResume).toLowerCase() !== 'false';
    const bytesPerGb = 1024 ** 3;

    let pausedByGuard = false;
    let lastFreeGb = null;
    let lastAction = null;

    return {
        getState() {
            return {
                enabled: safeMinGb > 0,
                minFreeGb: safeMinGb,
                resumeThresholdGb: safeMinGb + safeHysteresisGb,
                autoResume: shouldAutoResume,
                pausedByGuard,
                freeGb: lastFreeGb,
                lastAction
            };
        },
        async evaluate(freeBytes) {
            if (typeof freeBytes !== 'number' || !Number.isFinite(freeBytes) || freeBytes < 0) {
                return this.getState();
            }
            const freeGb = Number((freeBytes / bytesPerGb).toFixed(2));
            lastFreeGb = freeGb;

            if (safeMinGb <= 0) return this.getState();

            if (!pausedByGuard && freeGb < safeMinGb) {
                const res = await callAria2('pauseAll');
                if (res && !res.error) {
                    pausedByGuard = true;
                    lastAction = { type: 'paused', at: new Date().toISOString(), freeGb };
                }
            } else if (pausedByGuard && shouldAutoResume && freeGb >= safeMinGb + safeHysteresisGb) {
                const res = await callAria2('unpauseAll');
                if (res && !res.error) {
                    pausedByGuard = false;
                    lastAction = { type: 'resumed', at: new Date().toISOString(), freeGb };
                }
            }

            return this.getState();
        }
    };
}

function formatRemoteFs(dest) {
    const cleanRemote = String(dest.remote || '').trim().replace(/:$/, '');
    const cleanPath = String(dest.path || '').trim().replace(/^\/+|\/+$/g, '');
    return cleanPath ? `${cleanRemote}:${cleanPath}` : `${cleanRemote}:`;
}

function createQuotaFetcher({ ttlMs = 10 * 60 * 1000, callRclone }) {
    let cachedAt = 0;
    let cachedKey = '';
    let cachedQuotas = [];

    return {
        async getQuotas(destinations, force = false) {
            const enabled = (Array.isArray(destinations) ? destinations : [])
                .filter((d) => d && d.enabled && String(d.remote || '').trim());
            const key = enabled.map((d) => `${d.id}:${d.remote}:${d.path || ''}`).join('|');
            const now = Date.now();

            if (!force && key === cachedKey && cachedAt > 0 && (now - cachedAt) < ttlMs) {
                return cachedQuotas;
            }

            const results = await Promise.all(enabled.map(async (dest) => {
                const fsTarget = formatRemoteFs(dest);
                const about = await callRclone('operations/about', { fs: fsTarget });
                if (!about || typeof about !== 'object' || (about.total === undefined && about.used === undefined && about.free === undefined)) {
                    return {
                        id: dest.id,
                        name: dest.name,
                        remote: dest.remote,
                        path: dest.path || '',
                        fs: fsTarget,
                        supported: false,
                        total: null,
                        used: null,
                        free: null,
                        usedPercent: null,
                        warning: false
                    };
                }
                const total = Number.isFinite(Number(about.total)) ? Number(about.total) : null;
                const used = Number.isFinite(Number(about.used)) ? Number(about.used) : null;
                const free = Number.isFinite(Number(about.free)) ? Number(about.free) : null;
                const usedPercent = total && total > 0 && used !== null
                    ? Math.min(100, Math.round((used / total) * 100))
                    : null;
                return {
                    id: dest.id,
                    name: dest.name,
                    remote: dest.remote,
                    path: dest.path || '',
                    fs: fsTarget,
                    supported: true,
                    total,
                    used,
                    free,
                    usedPercent,
                    warning: usedPercent !== null && usedPercent >= 90
                };
            }));

            cachedAt = now;
            cachedKey = key;
            cachedQuotas = results;
            return results;
        }
    };
}

module.exports = {
    scanStrandedItems,
    createDiskGuard,
    createQuotaFetcher,
    formatRemoteFs
};
