const fs = require('fs');
const path = require('path');

function formatDateYmd(date = new Date()) {
    const y = date.getUTCFullYear();
    const m = String(date.getUTCMonth() + 1).padStart(2, '0');
    const d = String(date.getUTCDate()).padStart(2, '0');
    return `${y}${m}${d}`;
}

function selectSnapshotsToPrune(listEntries, keepDays, nowDate = new Date()) {
    const days = Number(keepDays);
    if (!Number.isInteger(days) || days <= 0) return [];
    const cutoffDate = new Date(nowDate.getTime() - days * 24 * 60 * 60 * 1000);
    const cutoff = formatDateYmd(cutoffDate);

    return (Array.isArray(listEntries) ? listEntries : [])
        .filter((entry) => entry && entry.IsDir === true && /^\d{8}$/.test(String(entry.Name || '')))
        .map((entry) => String(entry.Name))
        .filter((name) => name < cutoff)
        .sort();
}

function resolveBackupDest({ backupDest, destinations }) {
    if (backupDest && String(backupDest).trim()) {
        return String(backupDest).trim().replace(/\/+$/, '');
    }
    const first = (Array.isArray(destinations) ? destinations : [])
        .find((d) => d && d.enabled && String(d.remote || '').trim());
    if (!first) return '';
    return `${String(first.remote).trim().replace(/:$/, '')}:Aria2Backups`;
}

async function runCloudBackup({
    stateDir,
    cloudDestFile,
    stagingRoot,
    rcloneStagingRoot,
    backupDest,
    keepDays = 14,
    destinations = [],
    callRclone,
    backupLogFile
}) {
    const remoteDest = resolveBackupDest({ backupDest, destinations });
    const appendLog = (msg) => {
        if (!backupLogFile) return;
        try {
            fs.appendFileSync(backupLogFile, `${new Date().toUTCString()} [BACKUP] ${msg}\n`, { encoding: 'utf8', mode: 0o600 });
        } catch (_) { /* best effort */ }
    };

    if (!remoteDest) {
        const error = 'No backup destination configured (set BACKUP_DEST or enable a cloud destination).';
        appendLog(`ERROR: ${error}`);
        return { success: false, error };
    }

    const stagingDir = fs.mkdtempSync(path.join(stagingRoot, '.aria2-backup-'));
    const stagingName = path.basename(stagingDir);
    const rcloneSrcFs = path.posix.join(String(rcloneStagingRoot || stagingRoot).replace(/\/+$/, ''), stagingName);
    try {
        fs.chmodSync(stagingDir, 0o700);
        const aria2Conf = path.join(stateDir, 'aria2.conf');
        if (fs.existsSync(aria2Conf)) {
            const sanitized = fs.readFileSync(aria2Conf, 'utf8')
                .split('\n')
                .filter((line) => !line.startsWith('bt-tracker='))
                .map((line) => line.replace(/^(rpc-secret=).*/, '$1[REDACTED]'))
                .join('\n');
            fs.writeFileSync(path.join(stagingDir, 'aria2.conf.sanitized'), sanitized, { mode: 0o600 });
        }
        const scriptConf = path.join(stateDir, 'script.conf');
        if (fs.existsSync(scriptConf)) {
            fs.copyFileSync(scriptConf, path.join(stagingDir, 'script.conf'));
        }
        if (cloudDestFile && fs.existsSync(cloudDestFile)) {
            fs.copyFileSync(cloudDestFile, path.join(stagingDir, 'cloud-destinations.json'));
        }

        const dateTag = formatDateYmd(new Date());
        const targetDest = `${remoteDest}/${dateTag}`;
        const copyRes = await callRclone('sync/copy', { srcFs: rcloneSrcFs, dstFs: targetDest });
        if (!copyRes || copyRes.error) {
            const error = copyRes?.error || 'Backup sync/copy failed';
            appendLog(`ERROR: ${error}`);
            return { success: false, error };
        }

        const listRes = await callRclone('operations/list', { fs: targetDest, remote: '' });
        const uploadedCount = Array.isArray(listRes?.list) ? listRes.list.length : 0;
        if (uploadedCount === 0) {
            const error = `Backup verification failed at ${targetDest} (0 files listed)`;
            appendLog(`ERROR: ${error}`);
            return { success: false, error };
        }

        const rootList = await callRclone('operations/list', { fs: remoteDest, remote: '' });
        const pruned = [];
        for (const snap of selectSnapshotsToPrune(rootList?.list, keepDays)) {
            const purgeRes = await callRclone('operations/purge', { fs: `${remoteDest}/${snap}` });
            if (purgeRes && !purgeRes.error) pruned.push(snap);
        }

        appendLog(`Backup uploaded and verified (${uploadedCount} files) at ${targetDest}`);
        appendLog('Backup complete.');
        return { success: true, target: targetDest, uploadedCount, pruned };
    } catch (err) {
        appendLog(`ERROR: ${err.message}`);
        return { success: false, error: err.message };
    } finally {
        fs.rmSync(stagingDir, { recursive: true, force: true });
    }
}

module.exports = {
    selectSnapshotsToPrune,
    resolveBackupDest,
    runCloudBackup
};
