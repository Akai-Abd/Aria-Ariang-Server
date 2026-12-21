#!/usr/bin/env bash
# Lists and restores sanitized Aria2 config snapshots from cloud storage via Rclone RC API.
# Usage:
#   ./script/restore.sh --list
#   ./script/restore.sh <YYYYMMDD> [--dry-run] [--yes]
set -euo pipefail

RCLONE_RC_URL="${RCLONE_RC_URL:-http://rclone:5572}"
RCLONE_USER="${RCLONE_USER:-}"
RCLONE_PASS="${RCLONE_PASS:-}"
CONFIG_DIR="${CONFIG_DIR:-/config}"
CLOUD_DEST_FILE="${CLOUD_DEST_FILE:-${CONFIG_DIR}/cloud-destinations.json}"
RESTORE_STAGING_ROOT="${RESTORE_STAGING_ROOT:-/downloads}"

log() { echo "$(date) [RESTORE] $1"; }

if [ -z "$RCLONE_USER" ] || [ -z "$RCLONE_PASS" ]; then
    log "ERROR: RCLONE_USER and RCLONE_PASS must be set." >&2
    exit 1
fi
if ! command -v jq >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
    log "ERROR: jq and curl are required." >&2
    exit 1
fi

REMOTE_DEST="${BACKUP_DEST:-}"
if [ -z "$REMOTE_DEST" ] && [ -f "$CLOUD_DEST_FILE" ]; then
    FIRST_REMOTE=$(jq -r '.destinations[]? | select(.enabled == true and (.remote // "") != "") | (.remote | sub(":$"; ""))' "$CLOUD_DEST_FILE" 2>/dev/null | head -n 1 || true)
    if [ -n "$FIRST_REMOTE" ]; then
        REMOTE_DEST="${FIRST_REMOTE}:Aria2Backups"
    fi
fi
if [ -z "$REMOTE_DEST" ]; then
    log "ERROR: No backup destination configured (set BACKUP_DEST or enable a destination in $CLOUD_DEST_FILE)." >&2
    exit 1
fi

MODE=""
SNAPSHOT=""
DRY_RUN=false
ASSUME_YES=false

while [ $# -gt 0 ]; do
    case "$1" in
        --list) MODE="list"; shift ;;
        --dry-run) DRY_RUN=true; shift ;;
        --yes|-y) ASSUME_YES=true; shift ;;
        *)
            if [ -z "$SNAPSHOT" ]; then
                SNAPSHOT="$1"
                MODE="restore"
                shift
            else
                log "ERROR: Unexpected argument: $1" >&2
                exit 1
            fi
            ;;
    esac
done

list_snapshots() {
    local payload resp code body
    payload=$(jq -n --arg fs "${REMOTE_DEST%/}" --arg remote "" '{fs:$fs,remote:$remote}')
    resp=$(curl -sS --connect-timeout 10 --max-time 30 -u "${RCLONE_USER}:${RCLONE_PASS}" \
        -H "Content-Type: application/json" \
        --data-binary "$payload" \
        -w '\n%{http_code}' \
        "${RCLONE_RC_URL}/operations/list" 2>&1 || true)
    code=$(printf '%s\n' "$resp" | tail -n 1)
    body=$(printf '%s\n' "$resp" | sed '$d')
    if [[ ! "$code" =~ ^2[0-9][0-9]$ ]]; then
        log "ERROR: Failed to list snapshots at $REMOTE_DEST (HTTP ${code:-none}): ${body:-$resp}" >&2
        exit 1
    fi
    jq -r '.list[]? | select(.IsDir == true) | .Name // empty' <<< "$body" | grep -E '^[0-9]{8}$' | sort -r || true
}

if [ "$MODE" = "list" ] || [ -z "$MODE" ]; then
    echo "Available backup snapshots at ${REMOTE_DEST}:"
    SNAPS="$(list_snapshots)"
    if [ -z "$SNAPS" ]; then
        echo "  (none)"
    else
        printf '  %s\n' $SNAPS
    fi
    exit 0
fi

if ! [[ "$SNAPSHOT" =~ ^[0-9]{8}$ ]]; then
    log "ERROR: Snapshot must be YYYYMMDD, got: $SNAPSHOT" >&2
    exit 1
fi

RESTORE_DIR="$(mktemp -d "${RESTORE_STAGING_ROOT}/.aria2-restore.XXXXXX")"
chmod 700 "$RESTORE_DIR"
trap 'rm -rf "$RESTORE_DIR"' EXIT
if [ "$(id -u)" -eq 0 ]; then
    chown -R "${PUID:-1000}:${PGID:-1000}" "$RESTORE_DIR"
fi

SRC_FS="${REMOTE_DEST%/}/${SNAPSHOT}"
log "Pulling snapshot $SRC_FS into staging..."
COPY_PAYLOAD=$(jq -n --arg srcFs "$SRC_FS" --arg dstFs "$RESTORE_DIR" '{srcFs:$srcFs,dstFs:$dstFs}')
COPY_RESP=$(curl -sS --connect-timeout 10 --max-time 300 -u "${RCLONE_USER}:${RCLONE_PASS}" \
    -H "Content-Type: application/json" \
    --data-binary "$COPY_PAYLOAD" \
    -w '\n%{http_code}' \
    "${RCLONE_RC_URL}/sync/copy" 2>&1 || true)
COPY_CODE=$(printf '%s\n' "$COPY_RESP" | tail -n 1)
COPY_BODY=$(printf '%s\n' "$COPY_RESP" | sed '$d')
if [[ ! "$COPY_CODE" =~ ^2[0-9][0-9]$ ]] || jq -e '.error // empty' <<< "$COPY_BODY" >/dev/null 2>&1; then
    log "ERROR: Failed to pull snapshot $SRC_FS (HTTP ${COPY_CODE:-none}): ${COPY_BODY:-$COPY_RESP}" >&2
    exit 1
fi

RESTORE_TARGETS=("script.conf" "cloud-destinations.json")
SCRIPT_FILES=("upload.sh" "delete.sh" "clean.sh" "tracker.sh" "backup.sh" "core")

for f in "${RESTORE_TARGETS[@]}"; do
    if [ -f "$RESTORE_DIR/$f" ] && [ -f "$CONFIG_DIR/$f" ]; then
        echo "--- Diff: $f ---"
        diff -u "$CONFIG_DIR/$f" "$RESTORE_DIR/$f" || true
    fi
done
for s in "${SCRIPT_FILES[@]}"; do
    if [ -f "$RESTORE_DIR/$s" ] && [ -f "$CONFIG_DIR/script/$s" ]; then
        echo "--- Diff: script/$s ---"
        diff -u "$CONFIG_DIR/script/$s" "$RESTORE_DIR/$s" || true
    fi
done
if [ -f "$RESTORE_DIR/aria2.conf.sanitized" ]; then
    echo "NOTE: aria2.conf.sanitized staged for manual review (contains [REDACTED] rpc-secret; not auto-overwriting aria2.conf)."
fi

if [ "$DRY_RUN" = true ]; then
    log "Dry run complete — no files modified."
    exit 0
fi

if [ "$ASSUME_YES" != true ]; then
    read -r -p "Restore snapshot $SNAPSHOT (existing files backed up to *.bak)? [y/N] " reply
    case "$reply" in
        y|Y|yes|YES) ;;
        *) log "Cancelled by user."; exit 0 ;;
    esac
fi

mkdir -p "$CONFIG_DIR/script"
RESTORED=0
for f in "${RESTORE_TARGETS[@]}"; do
    if [ -f "$RESTORE_DIR/$f" ]; then
        [ -f "$CONFIG_DIR/$f" ] && cp "$CONFIG_DIR/$f" "$CONFIG_DIR/${f}.bak" && chmod 600 "$CONFIG_DIR/${f}.bak"
        cp "$RESTORE_DIR/$f" "$CONFIG_DIR/$f"
        chmod 600 "$CONFIG_DIR/$f"
        log "Restored $CONFIG_DIR/$f"
        RESTORED=$((RESTORED + 1))
    fi
done
for s in "${SCRIPT_FILES[@]}"; do
    if [ -f "$RESTORE_DIR/$s" ]; then
        [ -f "$CONFIG_DIR/script/$s" ] && cp "$CONFIG_DIR/script/$s" "$CONFIG_DIR/script/${s}.bak" && chmod 600 "$CONFIG_DIR/script/${s}.bak"
        cp "$RESTORE_DIR/$s" "$CONFIG_DIR/script/$s"
        if [ "$s" = "core" ]; then
            chmod 644 "$CONFIG_DIR/script/$s"
        else
            chmod 755 "$CONFIG_DIR/script/$s"
        fi
        log "Restored $CONFIG_DIR/script/$s"
        RESTORED=$((RESTORED + 1))
    fi
done
log "Restore complete (${RESTORED} files restored from $SNAPSHOT)."
