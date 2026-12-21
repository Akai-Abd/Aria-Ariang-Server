const express = require('express');
const http = require('http');
const socketIo = require('socket.io');
const axios = require('axios');
const cors = require('cors');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const app = express();
const ALLOWED_ORIGIN = process.env.CORS_ORIGIN || false;
app.use(cors({ origin: ALLOWED_ORIGIN }));
app.use(express.json({ limit: '1mb' }));

const server = http.createServer(app);
const io = socketIo(server, { cors: { origin: ALLOWED_ORIGIN } });

// Optional app-level HTTP Basic Auth (recommended when not behind Cloudflare Access)
const DASHBOARD_USER = process.env.DASHBOARD_USER || '';
const DASHBOARD_PASS = process.env.DASHBOARD_PASS || '';
const hasBasicAuth = Boolean(DASHBOARD_USER && DASHBOARD_PASS);

function safeEqualString(a, b) {
    const bufA = Buffer.from(String(a));
    const bufB = Buffer.from(String(b));
    if (bufA.length !== bufB.length) return false;
    return crypto.timingSafeEqual(bufA, bufB);
}

function checkBasicAuthHeader(authHeader) {
    if (!hasBasicAuth) return true;
    if (typeof authHeader !== 'string' || !authHeader.startsWith('Basic ')) return false;
    const decoded = Buffer.from(authHeader.slice(6), 'base64').toString('utf8');
    const sep = decoded.indexOf(':');
    if (sep === -1) return false;
    const user = decoded.slice(0, sep);
    const pass = decoded.slice(sep + 1);
    return safeEqualString(user, DASHBOARD_USER) && safeEqualString(pass, DASHBOARD_PASS);
}

if (hasBasicAuth) {
    app.use((req, res, next) => {
        if (req.path === '/api/health') return next();
        if (checkBasicAuthHeader(req.headers.authorization)) return next();
        res.setHeader('WWW-Authenticate', 'Basic realm="Nexly Live Dashboard"');
        return res.status(401).json({ error: 'Authentication required' });
    });
    io.use((socket, next) => {
        if (checkBasicAuthHeader(socket.handshake?.headers?.authorization)) return next();
        return next(new Error('Authentication required'));
    });
} else if (require.main === module) {
    console.warn('[WARN] DASHBOARD_USER/DASHBOARD_PASS not set — dashboard relies on reverse-proxy/Cloudflare Access auth.');
}

app.use(express.static('public'));

// Globals
global.ticks = 0;

// Configuration — fail fast if required secrets are missing
const ARIA2_URL = process.env.ARIA2_URL || 'http://aria2-pro:6800/jsonrpc';
const ARIA2_SECRET = process.env.ARIA2_SECRET;
const RCLONE_URL = process.env.RCLONE_URL || 'http://rclone:5572';
const RCLONE_USER = process.env.RCLONE_USER;
const RCLONE_PASS = process.env.RCLONE_PASS;

const missingVars = ['ARIA2_SECRET', 'RCLONE_USER', 'RCLONE_PASS'].filter((k) => !process.env[k]);
if (missingVars.length > 0) {
    console.error(`[FATAL] Missing required environment variables: ${missingVars.join(', ')}`);
    process.exit(1);
}

const LOG_FILE = process.env.LOG_FILE || (fs.existsSync('/logs/upload.log') ? '/logs/upload.log' : './aria2/upload.log');
const CLOUD_DEST_FILE = process.env.CLOUD_DEST_FILE || '/config/cloud-destinations.json';
const RCLONE_CONF_FILE = process.env.RCLONE_CONF_FILE || '/config/rclone/rclone.conf';
const DISK_PATH = process.env.DISK_PATH || (fs.existsSync('/data') ? '/data' : '/logs');

function formatSizeMb(bytes) {
    const num = Number(bytes);
    const safeBytes = Number.isFinite(num) && num >= 0 ? num : 0;
    return (safeBytes / 1024 / 1024).toFixed(1) + ' MB';
}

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

function validateRcloneConfig(config) {
    if (typeof config !== 'string') return 'config must be string';
    const trimmed = config.trim();
    if (trimmed.length === 0) return 'Invalid rclone.conf: config cannot be empty';
    if (!/^\s*\[[A-Za-z0-9_.-]+\]\s*$/m.test(trimmed)) {
        return 'Invalid rclone.conf: must contain at least one [remote] section header';
    }
    return null;
}

if (require.main === module) {
    console.log(`Starting Dashboard...`);
    console.log(`Aria2: ${ARIA2_URL}`);
    console.log(`Rclone: ${RCLONE_URL}`);
}

// ponytail: in-memory / sync read of recent upload logs (upload.log is auto-rotated at 1MB, <1ms read)
function getRecentLogs(count = 50) {
    try {
        if (fs.existsSync(LOG_FILE)) {
            const content = fs.readFileSync(LOG_FILE, 'utf8');
            return content.split('\n')
                .map(l => l.replace(/(?:\x1b|\\e)\[[0-9;]*[a-zA-Z]/g, '').trim())
                .filter(Boolean)
                .slice(-count);
        }
    } catch (e) {
        console.error('[LOGS] Failed to read log file:', e.message);
    }
    return [];
}

function computeNextLogStart(prevSize, currSize) {
    if (currSize > prevSize) return prevSize;
    if (currSize < prevSize) return currSize > 0 ? 0 : null;
    return null;
}

function isHttpHealthy(status) {
    return typeof status === 'number' && status >= 100 && status < 500;
}

let lastLogSize = 0;
function startLogWatcher() {
    try {
        if (fs.existsSync(LOG_FILE)) lastLogSize = fs.statSync(LOG_FILE).size;
    } catch (e) { }

    console.log(`Watching log file: ${LOG_FILE} (initial size: ${lastLogSize})`);
    fs.watchFile(LOG_FILE, { interval: 1000 }, (curr) => {
        const startOffset = computeNextLogStart(lastLogSize, curr.size);
        if (startOffset !== null) {
            const stream = fs.createReadStream(LOG_FILE, { start: startOffset, end: curr.size - 1, encoding: 'utf8' });
            let buffer = '';
            stream.on('data', chunk => { buffer += chunk; });
            stream.on('error', err => console.error('[LOGS] Stream read error:', err.message));
            stream.on('end', () => {
                const lines = buffer.split('\n')
                    .map(l => l.replace(/(?:\x1b|\\e)\[[0-9;]*[a-zA-Z]/g, '').trim())
                    .filter(Boolean);
                lines.forEach(line => io.emit('log', line));
            });
        }
        lastLogSize = curr.size;
    });
}

async function callAria2(method, params = []) {
    try {
        const payload = {
            jsonrpc: '2.0',
            method: `aria2.${method}`,
            id: 'nexly',
            params: [`token:${ARIA2_SECRET}`, ...params]
        };
        const response = await axios.post(ARIA2_URL, payload, { timeout: 2000 });
        return response.data;
    } catch (error) {
        console.error(`[ERROR] Aria2 ${method} failed: ${error.message}`);
        return null;
    }
}

async function callRclone(endpoint, data = {}) {
    try {
        const config = {
            timeout: 5000,
            headers: {
                'Content-Type': 'application/json'
            },
            auth: {
                username: RCLONE_USER,
                password: RCLONE_PASS
            }
        };
        // Explicitly send empty object if data is empty, ensuring Axios sends Content-Length: 2 / {}
        const payload = (data && Object.keys(data).length > 0) ? data : {};
        const response = await axios.post(`${RCLONE_URL}/${endpoint}`, payload, config);
        return response.data;
    } catch (error) {
        const errMsg = error.response?.data?.error;
        if (error.response?.status === 400 && typeof errMsg === 'string' && errMsg.includes('EOF')) {
            return null;
        }
        console.error(`[ERROR] Rclone ${endpoint} failed: ${error.message}`);
        return null;
    }
}

// CACHE FOR STATIC INFO & THROTTLED CHECKS
let cachedStaticInfo = null;
let cachedDiskInfo = { usedPercent: 0, free: '0G', total: '0G' };
let lastDiskCheck = 0;
let cachedHealth = { aria2: false, rclone: false, filebrowser: false, portainer: false };
let lastHealthCheck = 0;
let cachedAriaTrackerCount = 0;
let lastAriaTrackerCheck = 0;
let lastLoggedTrackerCount = -1;

function formatDiskGb(bytes) {
    return (bytes / 1024 / 1024 / 1024).toFixed(1) + 'G';
}

function getStaticSystemInfo() {
    if (cachedStaticInfo) return cachedStaticInfo;

    const info = { os: 'Linux', hostname: 'Unknown', cpuModel: 'Unknown CPU', cores: 2 };

    // 1. OS Info
    try {
        let osData;
        if (fs.existsSync('/host/usr/lib/os-release')) {
            osData = fs.readFileSync('/host/usr/lib/os-release', 'utf8');
        } else if (fs.existsSync('/host/etc/os-release')) {
            osData = fs.readFileSync('/host/etc/os-release', 'utf8');
        }

        if (osData) {
            const match = osData.match(/PRETTY_NAME="([^"]+)"/);
            if (match) info.os = match[1].replace(/"/g, '');
        }
    } catch (e) { }

    // Hostname
    try {
        info.hostname = fs.readFileSync('/host/etc/hostname', 'utf8').trim();
    } catch (e) { }

    // CPU Model & Cores
    try {
        const cpuInfo = fs.readFileSync('/host/proc/cpuinfo', 'utf8');
        const modelMatch = cpuInfo.match(/model name\s+:\s+(.+)/);
        if (modelMatch) info.cpuModel = modelMatch[1];
        info.cores = (cpuInfo.match(/^processor\s+:/gm) || []).length || 2;
    } catch (e) { }

    cachedStaticInfo = info;
    return info;
}

async function getSystemStats() {
    const staticInfo = getStaticSystemInfo();
    const stats = {
        disk: cachedDiskInfo,
        cpu: { load: 0, model: staticInfo.cpuModel, cores: staticInfo.cores },
        ram: { usedPercent: 0, total: '0G', used: '0G' },
        os: staticInfo.os,
        hostname: staticInfo.hostname
    };

    // 2. CPU Load (Dynamic, normalized by actual core count)
    try {
        const loadAvg = parseFloat(fs.readFileSync('/host/proc/loadavg', 'utf8').split(' ')[0]);
        const cores = Math.max(staticInfo.cores || 1, 1);
        stats.cpu.load = Math.min(Math.floor((loadAvg / cores) * 100), 100);
    } catch (e) { }

    // 3. RAM Info
    try {
        const memInfo = fs.readFileSync('/host/proc/meminfo', 'utf8');
        const totalMatch = memInfo.match(/MemTotal:\s+(\d+)/);
        const availMatch = memInfo.match(/MemAvailable:\s+(\d+)/);
        if (totalMatch && availMatch) {
            const totalKb = parseInt(totalMatch[1]);
            const availKb = parseInt(availMatch[1]);
            const usedKb = totalKb - availKb;

            stats.ram.usedPercent = Math.floor((usedKb / totalKb) * 100);
            stats.ram.total = (totalKb / 1024 / 1024).toFixed(1) + ' GB';
            stats.ram.used = (usedKb / 1024 / 1024).toFixed(1) + ' GB';
        }
    } catch (e) { }

    // 4. Disk Info (Throttled every 10s, native statfs — no shell exec)
    const now = Date.now();
    if (now - lastDiskCheck > 10000) {
        lastDiskCheck = now;
        try {
            const s = await fs.promises.statfs(DISK_PATH);
            const total = s.blocks * s.bsize;
            const free = s.bavail * s.bsize;
            const used = total - free;
            cachedDiskInfo = {
                total: formatDiskGb(total),
                free: formatDiskGb(free),
                usedPercent: total > 0 ? Math.round((used / total) * 100) : 0
            };
        } catch (e) {
            console.error('[DISK] statfs failed:', e.message);
        }
    }

    return stats;
}

const SERVICES = {
    aria2: ARIA2_URL,
    rclone: RCLONE_URL,
    filebrowser: process.env.FILEBROWSER_URL || 'http://filebrowser:80/download/',
    portainer: process.env.PORTAINER_URL || 'http://portainer:9000'
};

async function checkServiceHealth() {
    const now = Date.now();
    if (now - lastHealthCheck < 10000) return cachedHealth;
    lastHealthCheck = now;

    const timeout = 1500;
    const probeHttp = (url) => axios.get(url, { timeout, validateStatus: () => true })
        .then((res) => {
            if (isHttpHealthy(res.status)) return true;
            throw new Error(`HTTP ${res.status}`);
        });
    const fbHealthUrl = new URL('health', SERVICES.filebrowser).toString();
    const checks = await Promise.allSettled([
        axios.post(SERVICES.aria2, { jsonrpc: '2.0', method: 'aria2.getVersion', id: 'health', params: [`token:${ARIA2_SECRET}`] }, { timeout }),
        axios.post(`${SERVICES.rclone}/core/version`, {}, { timeout, auth: { username: RCLONE_USER, password: RCLONE_PASS } }),
        probeHttp(fbHealthUrl),
        probeHttp(SERVICES.portainer)
    ]);

    cachedHealth = {
        aria2: checks[0].status === 'fulfilled',
        rclone: checks[1].status === 'fulfilled',
        filebrowser: checks[2].status === 'fulfilled',
        portainer: checks[3].status === 'fulfilled'
    };
    return cachedHealth;
}

async function fetchStats() {
    const stats = {
        timestamp: Date.now(),
        network: { down: 0, up: 0, rcloneUp: 0 },
        activeTransfers: { downloads: [], uploads: [] },
        trackers: { active: 0, dead: 0 },
        system: {
            disk: { usedPercent: 0, free: '0G', total: '0G' },
            cpu: { load: 0, model: 'Unknown', cores: 0 },
            ram: { usedPercent: 0, total: '0G', used: '0G' },
            os: 'Linux'
        }
    };

    // Aria2
    const ariaGlobal = await callAria2('getGlobalStat');
    if (ariaGlobal && ariaGlobal.result) {
        stats.network.down += parseInt(ariaGlobal.result.downloadSpeed, 10) || 0;
        stats.network.up += parseInt(ariaGlobal.result.uploadSpeed, 10) || 0;
    }
    const ariaActive = await callAria2('tellActive', [['gid', 'totalLength', 'completedLength', 'downloadSpeed', 'files']]);
    if (ariaActive && ariaActive.result) {
        ariaActive.result.forEach(task => {
            let name = 'Unknown';
            if (task.files && task.files.length > 0) name = task.files[0].path.split('/').pop();
            // Fallback for metadata/magnet links
            if (!name || name === '') name = task.gid;

            stats.activeTransfers.downloads.push({
                name: name,
                progress: (parseInt(task.completedLength) / parseInt(task.totalLength)) * 100 || 0,
                speed: parseInt(task.downloadSpeed) || 0,
                size: formatSizeMb(task.totalLength)
            });
        });
    }

    // Tracker Stats (cached 60s; log only when count changes)
    const now = Date.now();
    if (now - lastAriaTrackerCheck > 60000) {
        lastAriaTrackerCheck = now;
        const ariaOptions = await callAria2('getGlobalOption');
        if (ariaOptions?.result?.['bt-tracker']) {
            const count = ariaOptions.result['bt-tracker'].split(',').filter(Boolean).length;
            cachedAriaTrackerCount = count;
            if (lastLoggedTrackerCount !== count) {
                console.log(`[INFO] Trackers loaded in Aria2: ${count}`);
                lastLoggedTrackerCount = count;
            }
        }
    }
    stats.trackers.active = cachedAriaTrackerCount;

    // Rclone Logic
    const rcloneStats = await callRclone('core/stats');

    if (rcloneStats && Array.isArray(rcloneStats.transferring) && rcloneStats.transferring.length > 0) {
        rcloneStats.transferring.forEach(transfer => {
            const speed = Number(transfer.speed || transfer.speedAvg) || 0;
            stats.network.up += speed;
            stats.network.rcloneUp += speed;
            stats.activeTransfers.uploads.push({
                name: transfer.name,
                progress: transfer.percentage || 0,
                speed,
                size: formatSizeMb(transfer.size)
            });
        });
    }



    stats.system = await getSystemStats();
    stats.services = await checkServiceHealth();
    return stats;
}

// ========== TRACKER HEALTH MONITORING ==========

let cachedWorkingTrackers = [];
let lastTrackerFetch = 0;
const TRACKER_CACHE_DURATION = 5 * 60 * 1000; // 5 minutes (reduced from 30)

const NEWTRACKON_URL = process.env.NEWTRACKON_URL || 'https://newtrackon.com/api/stable';

async function getWorkingTrackers() {
    const now = Date.now();
    if (cachedWorkingTrackers.length > 0 && (now - lastTrackerFetch) < TRACKER_CACHE_DURATION) {
        return cachedWorkingTrackers;
    }

    try {
        console.log('[TRACKER] Fetching working trackers from NewTrackon API...');
        const response = await axios.get(NEWTRACKON_URL, { timeout: 10000 });
        cachedWorkingTrackers = String(response.data || '').split('\n').map(t => t.trim()).filter(Boolean);
        lastTrackerFetch = now;
        console.log(`[TRACKER] Loaded ${cachedWorkingTrackers.length} working trackers`);
        return cachedWorkingTrackers;
    } catch (error) {
        console.error(`[TRACKER] Failed to fetch working trackers: ${error.message}`);
        return cachedWorkingTrackers; // Return cached data even if expired
    }
}

function normalizeTrackerUrl(url) {
    return String(url || '').trim().toLowerCase().replace(/\/+$/, '');
}

function filterDeadTrackers(currentTrackers, workingTrackers) {
    if (!Array.isArray(workingTrackers) || workingTrackers.length === 0) {
        return currentTrackers;
    }
    const workingSet = new Set(workingTrackers.map(normalizeTrackerUrl).filter(Boolean));
    return currentTrackers.filter(tracker => workingSet.has(normalizeTrackerUrl(tracker)));
}

function computeTrackerHealth(loadedTrackers, workingTrackers) {
    const seen = new Set();
    const dedupedLoaded = [];
    for (const raw of Array.isArray(loadedTrackers) ? loadedTrackers : []) {
        const trimmed = String(raw || '').trim();
        const key = normalizeTrackerUrl(trimmed);
        if (!key || seen.has(key)) continue;
        seen.add(key);
        dedupedLoaded.push(trimmed);
    }

    const stableApi = Array.isArray(workingTrackers) ? workingTrackers.length : 0;
    if (dedupedLoaded.length === 0) {
        return { working: [], dead: [], unknown: [], loaded: 0, stableApi };
    }
    if (stableApi === 0) {
        return { working: [], dead: [], unknown: dedupedLoaded, loaded: dedupedLoaded.length, stableApi: 0 };
    }

    const workingSet = new Set(workingTrackers.map(normalizeTrackerUrl).filter(Boolean));
    const working = [];
    const dead = [];
    for (const tracker of dedupedLoaded) {
        if (workingSet.has(normalizeTrackerUrl(tracker))) {
            working.push(tracker);
        } else {
            dead.push(tracker);
        }
    }
    return { working, dead, unknown: [], loaded: dedupedLoaded.length, stableApi };
}

async function cleanupDeadTrackers(gid = null) {
    const workingTrackers = await getWorkingTrackers();
    if (workingTrackers.length === 0) return 0;
    let totalRemoved = 0;

    try {
        const activeRes = gid ? null : await callAria2('tellActive', [['gid']]);
        const downloads = gid ? [{ gid }] : activeRes?.result;
        if (!downloads) return 0;

        for (const download of downloads) {
            const opts = await callAria2('getOption', [download.gid]);
            if (!opts || !opts.result || !opts.result['bt-tracker']) continue;

            const currentTrackers = opts.result['bt-tracker'].split(',').filter(t => t.trim() !== '');
            const cleanTrackers = filterDeadTrackers(currentTrackers, workingTrackers);

            if (cleanTrackers.length < currentTrackers.length) {
                const removed = currentTrackers.length - cleanTrackers.length;
                console.log(`[TRACKER] Removing ${removed} dead trackers from ${download.gid}`);

                await callAria2('changeOption', [download.gid, {
                    'bt-tracker': cleanTrackers.join(',')
                }]);

                totalRemoved += removed;
            }
        }

        console.log(`[TRACKER] Cleanup complete. Total removed: ${totalRemoved}`);
    } catch (error) {
        console.error(`[TRACKER] Cleanup failed: ${error.message}`);
    }

    return totalRemoved;
}

// ========== TOP TRACKER RECOMMENDATIONS ==========

async function getTopTrackers() {
    try {
        const workingTrackers = await getWorkingTrackers();

        // Return top 15 trackers with scoring
        return workingTrackers.slice(0, 15).map((url, idx) => ({
            url,
            rank: idx + 1,
            uptime: Math.max(95, 99.8 - (idx * 0.15)), // Estimated uptime %
            score: Math.max(70, 100 - (idx * 2))
        }));
    } catch (error) {
        console.error(`[TRACKER] Failed to get top trackers: ${error.message}`);
        return [];
    }
}

async function addTrackersToDownload(gid, trackerUrls) {
    try {
        const opts = await callAria2('getOption', [gid]);
        if (!opts || !opts.result) {
            console.warn(`[TRACKER] Could not get options for ${gid}`);
            return 0;
        }

        const currentTrackers = opts.result['bt-tracker'] ?
            opts.result['bt-tracker'].split(',').filter(t => t.trim() !== '') :
            [];

        // Merge and deduplicate
        const enhanced = [...new Set([...currentTrackers, ...trackerUrls])];
        const added = enhanced.length - currentTrackers.length;

        if (added > 0) {
            await callAria2('changeOption', [gid, {
                'bt-tracker': enhanced.join(',')
            }]);
            console.log(`[TRACKER] Added ${added} trackers to ${gid}`);
        }

        return added;
    } catch (error) {
        console.error(`[TRACKER] Failed to add trackers to ${gid}: ${error.message}`);
        return 0;
    }
}

async function enhanceAllDownloads() {
    try {
        const topTrackers = await getTopTrackers();
        const topUrls = topTrackers.slice(0, 10).map(t => t.url);

        const active = await callAria2('tellActive', [['gid']]);
        if (!active || !active.result) {
            console.log('[TRACKER] No active downloads to enhance');
            return { enhanced: 0, trackersAdded: 0 };
        }

        let totalAdded = 0;
        let enhanced = 0;

        for (const download of active.result) {
            const added = await addTrackersToDownload(download.gid, topUrls);
            if (added > 0) {
                totalAdded += added;
                enhanced++;
            }
        }

        console.log(`[TRACKER] Enhanced ${enhanced} downloads with ${totalAdded} total trackers`);
        return { enhanced, trackersAdded: totalAdded };
    } catch (error) {
        console.error(`[TRACKER] Enhance all failed: ${error.message}`);
        return { enhanced: 0, trackersAdded: 0 };
    }
}

// API endpoint for top trackers
app.get('/api/top-trackers', async (req, res) => {
    const trackers = await getTopTrackers();
    res.json({ trackers });
});

// API endpoint for adding trackers to downloads
app.post('/api/add-trackers', async (req, res) => {
    const { gid, trackerUrls } = req.body;

    if (!trackerUrls || !Array.isArray(trackerUrls)) {
        return res.status(400).json({ error: 'trackerUrls must be an array' });
    }
    const cleanTrackerUrls = trackerUrls.map((u) => (typeof u === 'string' ? u.trim() : null));
    if (cleanTrackerUrls.some((u) => !u || /[,\s]/.test(u))) {
        return res.status(400).json({ error: 'trackerUrls entries must be non-empty strings without commas or whitespace' });
    }

    // If no gid specified, add to first active download
    let targetGid = gid;
    if (!targetGid) {
        const active = await callAria2('tellActive', [['gid']]);
        if (active && active.result && active.result.length > 0) {
            targetGid = active.result[0].gid;
        } else {
            return res.status(404).json({ error: 'No active downloads found' });
        }
    }

    const added = await addTrackersToDownload(targetGid, cleanTrackerUrls);
    res.json({ success: true, added, gid: targetGid });
});

// API endpoint for enhancing all downloads
app.post('/api/enhance-all', async (req, res) => {
    const result = await enhanceAllDownloads();
    res.json({ success: true, ...result });
});

// API endpoint for manual tracker cleanup
app.post('/api/tracker-cleanup', async (req, res) => {
    const removed = await cleanupDeadTrackers();
    res.json({ success: true, removed });
});

// API endpoint for tracker health status (diffs Aria2 loaded trackers against NewTrackon stable list)
app.get('/api/tracker-health', async (req, res) => {
    try {
        if (req.query.refresh === 'true') {
            lastTrackerFetch = 0; // Invalidate cache
        }

        const [workingTrackers, ariaOptions] = await Promise.all([
            getWorkingTrackers(),
            callAria2('getGlobalOption')
        ]);
        const loadedRaw = ariaOptions?.result?.['bt-tracker'];
        const loadedTrackers = typeof loadedRaw === 'string'
            ? loadedRaw.split(',').map(t => t.trim()).filter(Boolean)
            : [];
        const health = computeTrackerHealth(loadedTrackers, workingTrackers);

        res.json({
            working: health.working.length,
            dead: health.dead.length,
            loaded: health.loaded,
            stableApi: health.stableApi,
            trackers: {
                working: health.working,
                dead: health.dead,
                unknown: health.unknown
            }
        });
    } catch (error) {
        console.error('[TRACKER] Health API failed:', error.message);
        res.json({ working: 0, dead: 0, loaded: 0, stableApi: 0, trackers: { working: [], dead: [], unknown: [] } });
    }
});

// ========== END TOP TRACKER RECOMMENDATIONS ==========

// ========== END TRACKER MONITORING ==========

// ========== MULTI-CLOUD STORAGE MANAGEMENT ==========

function readCloudDestinations() {
    try {
        if (fs.existsSync(CLOUD_DEST_FILE)) {
            return JSON.parse(fs.readFileSync(CLOUD_DEST_FILE, 'utf8'));
        }
    } catch (e) {
        console.error('[CLOUD] Failed to read destinations:', e.message);
    }
    return { destinations: [] };
}

function writeCloudDestinations(data) {
    atomicWriteFile(CLOUD_DEST_FILE, JSON.stringify(data, null, 2), 0o644);
}

// List all configured cloud destinations
app.get('/api/cloud/destinations', (req, res) => {
    res.json(readCloudDestinations());
});

// Add a new cloud destination
app.post('/api/cloud/destinations', (req, res) => {
    const { name, remote, path: destPath, icon } = req.body || {};
    if (typeof name !== 'string' || !name.trim() || typeof remote !== 'string' || !remote.trim()) {
        return res.status(400).json({ error: 'name and remote must be non-empty strings' });
    }
    if (destPath !== undefined && typeof destPath !== 'string') {
        return res.status(400).json({ error: 'path must be a string' });
    }
    if (icon !== undefined && typeof icon !== 'string') {
        return res.status(400).json({ error: 'icon must be a string' });
    }
    const cleanName = name.trim();
    const cleanRemote = remote.trim();
    const data = readCloudDestinations();
    const id = cleanName.toLowerCase().replace(/[^a-z0-9]/g, '-') + '-' + Date.now().toString(36);
    data.destinations.push({
        id,
        name: cleanName,
        remote: cleanRemote,
        path: destPath || '',
        enabled: true,
        icon: icon || '☁️'
    });
    writeCloudDestinations(data);
    res.json({ success: true, id });
});

// Update a cloud destination (whitelisted fields only)
app.put('/api/cloud/destinations/:id', (req, res) => {
    const data = readCloudDestinations();
    const idx = data.destinations.findIndex(d => d.id === req.params.id);
    if (idx === -1) return res.status(404).json({ error: 'Not found' });
    const allowed = ['name', 'remote', 'path', 'enabled', 'icon'];
    const body = req.body || {};
    for (const key of allowed) {
        if (Object.prototype.hasOwnProperty.call(body, key)) {
            if (key === 'enabled' && typeof body[key] !== 'boolean') {
                return res.status(400).json({ error: 'enabled must be a boolean' });
            }
            if (key !== 'enabled' && typeof body[key] !== 'string') {
                return res.status(400).json({ error: `${key} must be a string` });
            }
            if ((key === 'name' || key === 'remote') && !body[key].trim()) {
                return res.status(400).json({ error: `${key} must be a non-empty string` });
            }
            data.destinations[idx][key] = (key === 'name' || key === 'remote') ? body[key].trim() : body[key];
        }
    }
    writeCloudDestinations(data);
    res.json({ success: true });
});

// Delete a cloud destination
app.delete('/api/cloud/destinations/:id', (req, res) => {
    const data = readCloudDestinations();
    data.destinations = data.destinations.filter(d => d.id !== req.params.id);
    writeCloudDestinations(data);
    res.json({ success: true });
});

function parseRcloneConfRemotes() {
    try {
        if (fs.existsSync(RCLONE_CONF_FILE)) {
            const fileContent = fs.readFileSync(RCLONE_CONF_FILE, 'utf8');
            const remotes = [];
            let currentRemote = null;
            fileContent.split(String.fromCharCode(10)).forEach(line => {
                line = line.trim();
                if (line.startsWith('[') && line.endsWith(']')) {
                    currentRemote = line.substring(1, line.length - 1);
                    remotes.push({ name: currentRemote, type: 'cloud' });
                } else if (currentRemote && line.startsWith('type =')) {
                    const typeVal = line.split('=')[1].trim();
                    const r = remotes.find(x => x.name === currentRemote);
                    if (r) r.type = typeVal;
                }
            });
            return remotes;
        }
    } catch (e) {
        console.error('[RCLONE] Failed to parse rclone.conf:', e.message);
    }
    return [];
}

// Get raw rclone.conf content
app.get('/api/cloud/rclone-config', (req, res) => {
    try {
        const content = fs.existsSync(RCLONE_CONF_FILE) ? fs.readFileSync(RCLONE_CONF_FILE, 'utf8') : '';
        res.json({ success: true, config: content });
    } catch (e) {
        res.status(500).json({ error: e.message });
    }
});

// Update raw rclone.conf content (validated non-empty INI structure, backup, atomic rename)
app.post('/api/cloud/rclone-config', (req, res) => {
    try {
        const { config } = req.body || {};
        const validationError = validateRcloneConfig(config);
        if (validationError) {
            return res.status(400).json({ error: validationError });
        }
        const dir = path.dirname(RCLONE_CONF_FILE);
        if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
        if (fs.existsSync(RCLONE_CONF_FILE)) {
            const bakFile = `${RCLONE_CONF_FILE}.bak`;
            fs.copyFileSync(RCLONE_CONF_FILE, bakFile);
            fs.chmodSync(bakFile, 0o600);
        }
        atomicWriteFile(RCLONE_CONF_FILE, config, 0o600);
        res.json({ success: true });
    } catch (e) {
        res.status(500).json({ error: e.message });
    }
});

// List available rclone remotes (for the add destination UI)
app.get('/api/cloud/remotes', async (req, res) => {
    const remotesMap = new Map();
    const fileRemotes = parseRcloneConfRemotes();
    fileRemotes.forEach(r => remotesMap.set(r.name, r));

    const result = await callRclone('config/listremotes');
    if (result && result.remotes) {
        for (const name of result.remotes) {
            const cleanName = name.replace(/:$/, '');
            if (!remotesMap.has(cleanName)) {
                const info = await callRclone('config/get', { name: cleanName });
                remotesMap.set(cleanName, { name: cleanName, type: info?.type || 'unknown' });
            }
        }
    }
    res.json({ remotes: Array.from(remotesMap.values()) });
});

// Test a cloud destination by listing its root
app.post('/api/cloud/test', async (req, res) => {
    const { remote, path: destPath } = req.body || {};
    if (typeof remote !== 'string' || !remote.trim()) {
        return res.status(400).json({ error: 'remote must be a non-empty string' });
    }
    if (destPath !== undefined && typeof destPath !== 'string') {
        return res.status(400).json({ error: 'path must be a string' });
    }
    const cleanRemote = remote.trim().replace(/:$/, '');
    const fs_path = destPath ? `${cleanRemote}:${destPath}` : `${cleanRemote}:`;
    const result = await callRclone('operations/list', { fs: fs_path, remote: '' });
    if (result) {
        res.json({ success: true, message: `Connected to ${fs_path}` });
    } else {
        res.json({ success: false, message: `Failed to connect to ${fs_path}` });
    }
});

// ========== END MULTI-CLOUD STORAGE ==========

// API endpoint for recent logs
app.get('/api/logs', (req, res) => {
    res.json({ logs: getRecentLogs(50) });
});

// API endpoint for permanently clearing logs
app.delete('/api/logs', (req, res) => {
    try {
        if (fs.existsSync(LOG_FILE)) {
            fs.writeFileSync(LOG_FILE, '', 'utf8');
            lastLogSize = 0;
            io.emit('logs:cleared');
            return res.json({ success: true, message: 'Logs permanently cleared' });
        }
        res.status(404).json({ success: false, error: 'Log file not found' });
    } catch (e) {
        console.error('[LOGS] Failed to clear log file:', e.message);
        res.status(500).json({ success: false, error: e.message });
    }
});

// Health check endpoint (used by Docker healthcheck)
app.get('/api/health', (req, res) => {
    res.json({ status: 'ok', uptime: process.uptime() });
});

const PORT = 3000;
if (require.main === module) {
    startLogWatcher();
    // OPTIMIZED POLLING INTERVAL (2s, guarded against overlap and skipped when idle)
    let isPolling = false;
    setInterval(async () => {
        if (isPolling || io.engine.clientsCount === 0) return;
        isPolling = true;
        try {
            global.ticks++;
            const data = await fetchStats();
            io.emit('update', data);
        } catch (e) {
            console.error('[POLL] fetchStats failed:', e.message);
        } finally {
            isPolling = false;
        }
    }, 2000);

    io.on('connection', (socket) => {
        fetchStats().then(data => socket.emit('update', data)).catch(() => {});
        socket.emit('logs:init', getRecentLogs(50));
    });

    server.listen(PORT, () => {
        console.log(`Nexly Live Dashboard running on port ${PORT}`);
    });
}

module.exports = { app, formatSizeMb, atomicWriteFile, validateRcloneConfig, filterDeadTrackers, computeTrackerHealth, isHttpHealthy, computeNextLogStart };
