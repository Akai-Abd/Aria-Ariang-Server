#!/usr/bin/env bash
set -euo pipefail

#################################
# CONFIG
#################################
RCLONE_RC_URL="${RCLONE_RC_URL:-http://rclone:5572}"
RCLONE_USER="${RCLONE_USER:-}"
RCLONE_PASS="${RCLONE_PASS:-}"
CLOUD_DEST_FILE="${CLOUD_DEST_FILE:-/config/cloud-destinations.json}"
LOG_FILE="${LOG_FILE:-/config/upload.log}"
LOCK_FILE="${LOCK_FILE:-/config/upload.lock}"
LOG_MAX_BYTES=1048576  # 1MB — copytruncate when exceeded

STABILITY_WAIT="${STABILITY_WAIT:-15}"
POLL_INTERVAL="${POLL_INTERVAL:-2}"
MAX_POLL_TIME=14400       # 4 hours
MAX_POLL_FAILURES=5       # Abort poll if rclone restarts / loses job

# Backoff tuning
MAX_START_RETRIES=5
BASE_DELAY=5
MAX_DELAY=120

# Full upload retry (for timeouts/failures)
MAX_UPLOAD_RETRIES=3

#################################
# LOG HELPER (strips ANSI codes)
#################################
log() {
    local msg
    msg="$(date) $1"
    printf '%s\n' "$msg" | sed 's/\x1B\[[0-9;]*m//g' >> "$LOG_FILE"
}

#################################
# LOG ROTATION (copytruncate keeps bind-mount inode intact)
#################################
rotate_log() {
    if [ -f "$LOG_FILE" ]; then
        local size
        size=$(stat -c%s "$LOG_FILE" 2>/dev/null || stat -f%z "$LOG_FILE" 2>/dev/null || echo 0)
        if [ "$size" -gt "$LOG_MAX_BYTES" ]; then
            [ -f "${LOG_FILE}.2" ] && mv "${LOG_FILE}.2" "${LOG_FILE}.3"
            [ -f "${LOG_FILE}.1" ] && mv "${LOG_FILE}.1" "${LOG_FILE}.2"
            cp "$LOG_FILE" "${LOG_FILE}.1"
            : > "$LOG_FILE"
        fi
    fi
}

rotate_log

#################################
# AUTH & DEPENDENCY CHECK
#################################
if [ -z "$RCLONE_USER" ] || [ -z "$RCLONE_PASS" ]; then
    log "[ERROR] RCLONE_USER and RCLONE_PASS environment variables must be set. Keeping local files."
    exit 1
fi
if ! command -v jq >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1; then
    log "[ERROR] jq and curl are required for uploads. Keeping local files."
    exit 1
fi
RCLONE_AUTH="${RCLONE_USER}:${RCLONE_PASS}"

#################################
# LOCK (wait for previous upload to finish)
#################################
exec 9>"$LOCK_FILE"
MAX_WAIT_TIME=7200
WAIT_INTERVAL=5
ELAPSED=0

log "[INFO] Waiting for upload lock..."

while ! flock -n 9; do
    if [ "$ELAPSED" -ge "$MAX_WAIT_TIME" ]; then
        log "[ERROR] Failed to acquire lock after ${MAX_WAIT_TIME}s"
        exit 1
    fi
    sleep "$WAIT_INTERVAL"
    ELAPSED=$((ELAPSED + WAIT_INTERVAL))
done

log "[INFO] Lock acquired after ${ELAPSED}s, starting upload..."

#################################
# INPUT
#################################
if [ $# -lt 3 ] || [ -z "${3:-}" ]; then
    log "[INFO] Skipping upload - missing download path argument"
    exit 0
fi

DOWNLOAD_PATH="${3%/}"
RELATIVE_PATH="${DOWNLOAD_PATH#/downloads/}"
TOP_NAME="$(cut -d/ -f1 <<< "$RELATIVE_PATH")"
FINAL_TARGET="/downloads/$TOP_NAME"

#################################
# VALIDATION
#################################
if [ -z "$TOP_NAME" ] || [ "$TOP_NAME" = "." ] || [ "$TOP_NAME" = ".." ] || [ "$FINAL_TARGET" = "/downloads/" ]; then
    log "[INFO] Skipping upload - empty or invalid target name"
    exit 0
fi

if [ ! -e "$FINAL_TARGET" ]; then
    log "[INFO] Skipping upload - target does not exist: $FINAL_TARGET"
    exit 0
fi

#################################
# TORRENT CHECK (prevent premature upload)
#################################
ARIA2_CONTROL_COUNT=0

if [ -d "$FINAL_TARGET" ]; then
    ARIA2_CONTROL_COUNT=$(find "$FINAL_TARGET" -name "*.aria2" 2>/dev/null | wc -l | tr -d ' ')
fi

if [ -f "${FINAL_TARGET}.aria2" ]; then
    ARIA2_CONTROL_COUNT=$((ARIA2_CONTROL_COUNT + 1))
fi

if [ "$ARIA2_CONTROL_COUNT" -gt 0 ]; then
    log "[INFO] Download still in progress ($ARIA2_CONTROL_COUNT control files remaining). Skipping upload for: $TOP_NAME"
    exit 0
fi

#################################
# LOAD CLOUD DESTINATIONS
#################################
DEST_ARRAY=()
if [ -f "$CLOUD_DEST_FILE" ]; then
    if ! RAW_DESTS=$(
        jq -r '
            .destinations[]?
            | select(.enabled == true and (.remote // "") != "")
            | (.remote | sub(":$"; "")) + ":" + ((.path // "") | sub("^/+"; "") | sub("/+$"; ""))
        ' "$CLOUD_DEST_FILE" 2>/dev/null
    ); then
        log "[ERROR] Failed to parse $CLOUD_DEST_FILE — keeping local files for: $TOP_NAME"
        exit 1
    fi
    if [ -n "$RAW_DESTS" ]; then
        mapfile -t DEST_ARRAY <<< "$RAW_DESTS"
    fi
fi

# Strip any blank entries
CLEAN_DESTS=()
for d in "${DEST_ARRAY[@]}"; do
    [ -n "$d" ] && CLEAN_DESTS+=("$d")
done

if [ "${#CLEAN_DESTS[@]}" -eq 0 ]; then
    log "[WARN] No enabled cloud destinations configured in $CLOUD_DEST_FILE — keeping local files for: $TOP_NAME"
    exit 0
fi

#################################
# UPLOAD FUNCTION (single destination)
#################################
do_upload() {
    local REMOTE_DEST="$1"
    local ATTEMPT=1
    local DELAY=$BASE_DELAY
    local JOB_ID=""
    local DEST_PATH=""

    if [ -d "$FINAL_TARGET" ]; then
        OPERATION="sync/copy"
        if [[ "$REMOTE_DEST" == *: ]]; then
            DEST_PATH="${REMOTE_DEST}${TOP_NAME}"
        else
            DEST_PATH="${REMOTE_DEST}/${TOP_NAME}"
        fi
        JSON_PAYLOAD=$(jq -n \
            --arg srcFs "$FINAL_TARGET" \
            --arg dstFs "$DEST_PATH" \
            --argjson _async true \
            '{srcFs:$srcFs,dstFs:$dstFs,_async:$_async}')
    else
        OPERATION="operations/copyfile"
        JSON_PAYLOAD=$(jq -n \
            --arg srcFs "/downloads" \
            --arg srcRemote "$TOP_NAME" \
            --arg dstFs "$REMOTE_DEST" \
            --arg dstRemote "$TOP_NAME" \
            --argjson _async true \
            '{srcFs:$srcFs,srcRemote:$srcRemote,dstFs:$dstFs,dstRemote:$dstRemote,_async:$_async}')
    fi

    # Start job with backoff
    while [ "$ATTEMPT" -le "$MAX_START_RETRIES" ]; do
        RESPONSE=$(curl -fsS -u "$RCLONE_AUTH" \
            -H "Content-Type: application/json" \
            --data-binary "$JSON_PAYLOAD" \
            "$RCLONE_RC_URL/$OPERATION" 2>/dev/null || true)

        JOB_ID=$(jq -r '.jobid // empty' <<< "$RESPONSE" 2>/dev/null || true)

        if [ -n "$JOB_ID" ]; then
            log "[INFO] Rclone job started for $REMOTE_DEST (attempt $ATTEMPT): $JOB_ID"
            break
        fi

        log "[WARN] Failed to start upload to $REMOTE_DEST (attempt $ATTEMPT). Retrying in ${DELAY}s..."
        sleep "$DELAY"
        DELAY=$((DELAY * 2))
        [ "$DELAY" -gt "$MAX_DELAY" ] && DELAY=$MAX_DELAY
        ATTEMPT=$((ATTEMPT + 1))
    done

    if [ -z "$JOB_ID" ]; then
        log "[ERROR] Could not start upload to $REMOTE_DEST after ${MAX_START_RETRIES} attempts"
        return 1
    fi

    # Poll job status
    local START_TIME POLL_FAILURES=0 STATUS_PAYLOAD
    START_TIME=$(date +%s)
    STATUS_PAYLOAD=$(jq -n --argjson jobid "$JOB_ID" '{jobid:$jobid}')

    while true; do
        STATUS=$(curl -fsS -u "$RCLONE_AUTH" \
            -H "Content-Type: application/json" \
            --data-binary "$STATUS_PAYLOAD" \
            "$RCLONE_RC_URL/job/status" 2>/dev/null || true)

        if [ -z "$STATUS" ]; then
            POLL_FAILURES=$((POLL_FAILURES + 1))
            if [ "$POLL_FAILURES" -ge "$MAX_POLL_FAILURES" ]; then
                log "[ERROR] Lost contact with rclone job $JOB_ID after ${POLL_FAILURES} consecutive poll failures"
                return 1
            fi
            sleep "$POLL_INTERVAL"
            continue
        fi
        POLL_FAILURES=0

        FINISHED=$(jq -r '.finished // false' <<< "$STATUS" 2>/dev/null || echo false)
        SUCCESS=$(jq -r '.success // false' <<< "$STATUS" 2>/dev/null || echo false)
        ERROR_MSG=$(jq -r '.error // empty' <<< "$STATUS" 2>/dev/null || true)

        if [ "$FINISHED" = "true" ]; then
            if [ "$SUCCESS" = "true" ]; then
                return 0
            else
                log "[ERROR] Upload to $REMOTE_DEST failed: $ERROR_MSG"
                return 1
            fi
        fi

        if [ -n "$ERROR_MSG" ]; then
            log "[ERROR] Upload job $JOB_ID error on $REMOTE_DEST: $ERROR_MSG"
            return 1
        fi

        NOW=$(date +%s)
        if [ $((NOW - START_TIME)) -gt "$MAX_POLL_TIME" ]; then
            log "[ERROR] Upload to $REMOTE_DEST timed out after ${MAX_POLL_TIME}s"
            return 1
        fi

        sleep "$POLL_INTERVAL"
    done
}

#################################
# MAIN: Upload to all enabled destinations
#################################
log "[INFO] UPLOAD STARTED: $TOP_NAME"
log "[INFO] Waiting ${STABILITY_WAIT}s for file stability..."
sleep "$STABILITY_WAIT"

log "[INFO] Uploading to ${#CLEAN_DESTS[@]} destination(s)"

ALL_SUCCESS=true

for DEST in "${CLEAN_DESTS[@]}"; do
    log "[INFO] Uploading to: $DEST"

    UPLOAD_ATTEMPT=1
    DEST_SUCCESS=false
    while [ "$UPLOAD_ATTEMPT" -le "$MAX_UPLOAD_RETRIES" ]; do
        if do_upload "$DEST"; then
            log "[SUCCESS] Upload to $DEST finished: $TOP_NAME"
            DEST_SUCCESS=true
            break
        fi

        if [ "$UPLOAD_ATTEMPT" -lt "$MAX_UPLOAD_RETRIES" ]; then
            BACKOFF=$((UPLOAD_ATTEMPT * 60))
            log "[WARN] Upload attempt $UPLOAD_ATTEMPT to $DEST failed. Retrying in ${BACKOFF}s..."
            sleep "$BACKOFF"
        fi
        UPLOAD_ATTEMPT=$((UPLOAD_ATTEMPT + 1))
    done

    if [ "$DEST_SUCCESS" = false ]; then
        log "[ERROR] Upload to $DEST FAILED after $MAX_UPLOAD_RETRIES attempts"
        ALL_SUCCESS=false
    fi
done

if [ "$ALL_SUCCESS" = true ]; then
    log "[SUCCESS] All uploads complete for: $TOP_NAME — cleaning up local files"
    [ -f "${FINAL_TARGET}.aria2" ] && rm -f "${FINAL_TARGET}.aria2"
    if [ -d "$FINAL_TARGET" ]; then
        find "$FINAL_TARGET" -name "*.aria2" -delete 2>/dev/null || true
    fi
    rm -rf "$FINAL_TARGET"
    exit 0
else
    log "[ERROR] Some destinations failed for: $TOP_NAME — local files kept"
    exit 1
fi
