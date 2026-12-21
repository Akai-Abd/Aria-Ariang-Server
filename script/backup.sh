#!/usr/bin/env bash
# Backs up non-secret config files to cloud storage via Rclone RC API
# Run manually or via cron: 0 3 * * * /config/script/backup.sh
set -euo pipefail

RCLONE_RC_URL="${RCLONE_RC_URL:-http://rclone:5572}"
RCLONE_USER="${RCLONE_USER:-}"
RCLONE_PASS="${RCLONE_PASS:-}"
CLOUD_DEST_FILE="${CLOUD_DEST_FILE:-/config/cloud-destinations.json}"
BACKUP_STAGING_ROOT="${BACKUP_STAGING_ROOT:-/downloads}"
BACKUP_DIR="$(mktemp -d "${BACKUP_STAGING_ROOT}/.aria2-backup.XXXXXX")"
chmod 700 "$BACKUP_DIR"
DATE=$(date +%Y%m%d)

trap 'rm -rf "$BACKUP_DIR"' EXIT

log() { echo "$(date) [BACKUP] $1"; }

if [ -z "$RCLONE_USER" ] || [ -z "$RCLONE_PASS" ]; then
    log "ERROR: RCLONE_USER and RCLONE_PASS must be set."
    exit 1
fi

if ! command -v jq >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
    log "ERROR: jq and curl are required."
    exit 1
fi

# Resolve backup destination: explicit BACKUP_DEST env var or first enabled remote
REMOTE_DEST="${BACKUP_DEST:-}"
if [ -z "$REMOTE_DEST" ] && [ -f "$CLOUD_DEST_FILE" ]; then
    FIRST_REMOTE=$(jq -r '.destinations[]? | select(.enabled == true and (.remote // "") != "") | (.remote | sub(":$"; ""))' "$CLOUD_DEST_FILE" 2>/dev/null | head -n 1 || true)
    if [ -n "$FIRST_REMOTE" ]; then
        REMOTE_DEST="${FIRST_REMOTE}:Aria2Backups"
    fi
fi

if [ -z "$REMOTE_DEST" ]; then
    log "ERROR: No backup destination configured (set BACKUP_DEST or enable a destination in $CLOUD_DEST_FILE)."
    exit 1
fi

log "Starting config backup..."

# Collect configs (redact secrets like rpc-secret; skip large tracker list)
if [ -f /config/aria2.conf ]; then
    sed -E 's/^(rpc-secret=).*/\1[REDACTED]/; /^bt-tracker=/d' /config/aria2.conf > "$BACKUP_DIR/aria2.conf.sanitized"
fi
[ -f /config/script.conf ] && cp /config/script.conf "$BACKUP_DIR/"
[ -f "$CLOUD_DEST_FILE" ] && cp "$CLOUD_DEST_FILE" "$BACKUP_DIR/"
for s in upload.sh delete.sh clean.sh tracker.sh backup.sh core; do
    [ -f "/config/script/$s" ] && cp "/config/script/$s" "$BACKUP_DIR/"
done

# Ensure non-root rclone container (PUID:PGID) can read the staged backup even when cron/exec runs as root
if [ "$(id -u)" -eq 0 ]; then
    chown -R "${PUID:-1000}:${PGID:-1000}" "$BACKUP_DIR"
fi
chmod 700 "$BACKUP_DIR"
chmod 600 "$BACKUP_DIR"/* 2>/dev/null || true

TARGET_DEST="${REMOTE_DEST%/}/${DATE}"
log "Files collected. Uploading to $TARGET_DEST ..."

PAYLOAD=$(jq -n \
    --arg srcFs "$BACKUP_DIR" \
    --arg dstFs "$TARGET_DEST" \
    '{srcFs:$srcFs,dstFs:$dstFs}')

RAW_RESP=$(curl -sS --connect-timeout 10 --max-time 300 -u "${RCLONE_USER}:${RCLONE_PASS}" \
    -H "Content-Type: application/json" \
    --data-binary "$PAYLOAD" \
    -w '\n%{http_code}' \
    "${RCLONE_RC_URL}/sync/copy" 2>&1 || true)

HTTP_CODE=$(printf '%s\n' "$RAW_RESP" | tail -n 1)
BODY=$(printf '%s\n' "$RAW_RESP" | sed '$d')

if [[ ! "$HTTP_CODE" =~ ^2[0-9][0-9]$ ]] || jq -e '.error // empty' <<< "$BODY" >/dev/null 2>&1; then
    log "ERROR: Backup upload failed (HTTP ${HTTP_CODE:-none}): ${BODY:-$RAW_RESP}"
    exit 1
fi

# Verify files actually landed on remote (rclone /sync/copy returns HTTP 200 {} on local permission errors)
LIST_PAYLOAD=$(jq -n --arg fs "$TARGET_DEST" --arg remote "" '{fs:$fs,remote:$remote}')
LIST_RESP=$(curl -sS --connect-timeout 10 --max-time 30 -u "${RCLONE_USER}:${RCLONE_PASS}" \
    -H "Content-Type: application/json" \
    --data-binary "$LIST_PAYLOAD" \
    -w '\n%{http_code}' \
    "${RCLONE_RC_URL}/operations/list" 2>&1 || true)
LIST_CODE=$(printf '%s\n' "$LIST_RESP" | tail -n 1)
LIST_BODY=$(printf '%s\n' "$LIST_RESP" | sed '$d')
UPLOADED_COUNT=$(jq -r '(.list // []) | length' <<< "$LIST_BODY" 2>/dev/null || echo 0)

if [[ "$LIST_CODE" =~ ^2[0-9][0-9]$ ]] && [ "$UPLOADED_COUNT" -gt 0 ]; then
    log "Backup uploaded and verified (${UPLOADED_COUNT} files) at $TARGET_DEST (HTTP $HTTP_CODE)"
    log "Backup complete."
    exit 0
else
    log "ERROR: Backup verification failed at $TARGET_DEST (HTTP ${LIST_CODE:-none}, files=${UPLOADED_COUNT}): ${LIST_BODY:-$LIST_RESP}"
    exit 1
fi
