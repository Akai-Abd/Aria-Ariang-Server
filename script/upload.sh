#!/usr/bin/env bash
set -euo pipefail

#################################
# CONFIG
#################################
RCLONE_RC_URL="${RCLONE_RC_URL:-http://rclone:5572}"
RCLONE_USER="${RCLONE_USER:-}"
RCLONE_PASS="${RCLONE_PASS:-}"
CLOUD_DEST_FILE="${CLOUD_DEST_FILE:-/config/cloud-destinations.json}"
ARIA2_CONF="${ARIA2_CONF:-/config/aria2.conf}"
SCRIPT_CONF="${SCRIPT_CONF:-/config/script.conf}"
ARIA2_RPC_URL="${ARIA2_RPC_URL:-}"
LOG_FILE="${LOG_FILE:-/config/upload.log}"
LOCK_FILE="${LOCK_FILE:-/config/upload.lock}"
UPLOAD_QUEUE_FILE="${UPLOAD_QUEUE_FILE:-/config/upload-queue.json}"
HISTORY_FILE="${HISTORY_FILE:-/config/history.jsonl}"
LOG_MAX_BYTES=1048576  # 1MB — copytruncate when exceeded

STABILITY_WAIT="${STABILITY_WAIT:-15}"
POLL_INTERVAL="${POLL_INTERVAL:-2}"
MAX_POLL_TIME=14400       # 4 hours
MAX_POLL_FAILURES=5       # Abort poll if rclone restarts / loses job
CURL_CONNECT_TIMEOUT="${CURL_CONNECT_TIMEOUT:-10}"
CURL_START_MAX_TIME="${CURL_START_MAX_TIME:-60}"
CURL_STATUS_MAX_TIME="${CURL_STATUS_MAX_TIME:-30}"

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

rotate_history() {
    if [ -f "$HISTORY_FILE" ]; then
        local size
        size=$(stat -c%s "$HISTORY_FILE" 2>/dev/null || stat -f%z "$HISTORY_FILE" 2>/dev/null || echo 0)
        if [ "$size" -gt "$LOG_MAX_BYTES" ]; then
            local tmp="${HISTORY_FILE}.tmp"
            tail -n 500 "$HISTORY_FILE" > "$tmp" && cat "$tmp" > "$HISTORY_FILE" && rm -f "$tmp"
        fi
    fi
}

get_target_bytes() {
    local target="$1"
    if [ -d "$target" ]; then
        du -sb "$target" 2>/dev/null | awk '{print $1}' || echo 0
    elif [ -f "$target" ]; then
        stat -c%s "$target" 2>/dev/null || stat -f%z "$target" 2>/dev/null || echo 0
    else
        echo 0
    fi
}

record_history() {
    local status="$1" dest="$2" bytes="$3" duration_sec="$4" err_msg="$5"
    [ -z "$HISTORY_FILE" ] && return 0
    rotate_history
    local avg_bps=0 ts
    if [ "$duration_sec" -gt 0 ] && [ "$bytes" -gt 0 ]; then
        avg_bps=$((bytes / duration_sec))
    elif [ "$bytes" -gt 0 ]; then
        avg_bps="$bytes"
    fi
    ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    jq -cn \
        --arg timestamp "$ts" \
        --arg name "$TOP_NAME" \
        --arg relPath "$REL_TARGET" \
        --argjson bytes "${bytes:-0}" \
        --argjson durationSec "${duration_sec:-0}" \
        --argjson avgBps "${avg_bps:-0}" \
        --arg destination "$dest" \
        --arg status "$status" \
        --arg error "$err_msg" \
        '{timestamp:$timestamp,name:$name,relPath:$relPath,bytes:$bytes,durationSec:$durationSec,avgBps:$avgBps,destination:$destination,status:$status,error:$error}' \
        >> "$HISTORY_FILE" 2>/dev/null || log "[WARN] Failed to write history entry"
}

upsert_queue_failure() {
    local failed_json="$1" last_error="$2" bytes="$3"
    [ -z "$UPLOAD_QUEUE_FILE" ] && return 0
    local ts tmp existing='{"items":[]}'
    ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
    if [ -s "$UPLOAD_QUEUE_FILE" ] && jq -e '.items | type == "array"' "$UPLOAD_QUEUE_FILE" >/dev/null 2>&1; then
        existing="$(cat "$UPLOAD_QUEUE_FILE")"
    fi
    tmp="${UPLOAD_QUEUE_FILE}.tmp.$$"
    if printf '%s' "$existing" | jq \
        --arg relPath "$REL_TARGET" \
        --arg name "$TOP_NAME" \
        --argjson bytes "${bytes:-0}" \
        --argjson failedDests "$failed_json" \
        --arg lastError "$last_error" \
        --arg ts "$ts" \
        '
        .items = (
            (.items | map(select(.relPath != $relPath)))
            + [{
                relPath: $relPath,
                name: $name,
                bytes: $bytes,
                failedDests: $failedDests,
                lastError: $lastError,
                attempts: (((.items | map(select(.relPath == $relPath)) | .[0].attempts) // 0) + 1),
                updatedAt: $ts
            }]
        )
        ' > "$tmp" 2>/dev/null; then
        mv "$tmp" "$UPLOAD_QUEUE_FILE"
    else
        rm -f "$tmp"
        log "[WARN] Failed to update upload queue file"
    fi
}

remove_queue_entry() {
    [ -z "$UPLOAD_QUEUE_FILE" ] || [ ! -s "$UPLOAD_QUEUE_FILE" ] && return 0
    if ! jq -e '.items | type == "array"' "$UPLOAD_QUEUE_FILE" >/dev/null 2>&1; then
        return 0
    fi
    local tmp="${UPLOAD_QUEUE_FILE}.tmp.$$"
    if jq --arg relPath "$REL_TARGET" '.items |= map(select(.relPath != $relPath))' "$UPLOAD_QUEUE_FILE" > "$tmp" 2>/dev/null; then
        mv "$tmp" "$UPLOAD_QUEUE_FILE"
    else
        rm -f "$tmp"
    fi
}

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
rotate_log

#################################
# INPUT & ARIA2 TASK METADATA
#################################
if [ $# -lt 3 ] || [ -z "${3:-}" ]; then
    log "[INFO] Skipping upload - missing download path argument"
    exit 0
fi

TASK_GID="${1:-}"
FILE_NUM="${2:-}"
DOWNLOAD_PATH="${3%/}"
ARIA2_TASK_DIR=""
ARIA2_INFO_HASH=""
TORRENT_FILE=""

if [[ "$DOWNLOAD_PATH" != /downloads/* ]] || [[ "$DOWNLOAD_PATH/" == */../* ]] || [[ "$DOWNLOAD_PATH/" == */./* ]]; then
    log "[INFO] Skipping upload - path outside /downloads or contains invalid segment: $DOWNLOAD_PATH"
    exit 0
fi

fetch_task_metadata() {
    [ -z "$TASK_GID" ] && return 0

    local rpc_url="$ARIA2_RPC_URL"
    local rpc_port="6800"
    local rpc_secret="${RPC_SECRET:-}"
    if [ -f "$ARIA2_CONF" ]; then
        local conf_port conf_secret
        conf_port="$(grep -m1 '^rpc-listen-port=' "$ARIA2_CONF" | cut -d= -f2- | tr -d '[:space:]' || true)"
        [ -n "$conf_port" ] && rpc_port="$conf_port"
        if [ -z "$rpc_secret" ]; then
            conf_secret="$(grep -m1 '^rpc-secret=' "$ARIA2_CONF" | cut -d= -f2- || true)"
            [ -n "$conf_secret" ] && rpc_secret="$conf_secret"
        fi
    fi
    [ -z "$rpc_url" ] && rpc_url="http://127.0.0.1:${rpc_port}/jsonrpc"

    local payload resp
    if [ -n "$rpc_secret" ]; then
        payload=$(jq -n --arg token "token:${rpc_secret}" --arg gid "$TASK_GID" \
            '{jsonrpc:"2.0",id:"upload",method:"aria2.tellStatus",params:[$token,$gid,["infoHash","dir"]]}')
    else
        payload=$(jq -n --arg gid "$TASK_GID" \
            '{jsonrpc:"2.0",id:"upload",method:"aria2.tellStatus",params:[$gid,["infoHash","dir"]]}')
    fi

    resp=$(curl -fsS --connect-timeout 5 --max-time 10 \
        -H "Content-Type: application/json" \
        --data-binary "$payload" \
        "$rpc_url" 2>/dev/null || true)
    [ -z "$resp" ] && return 0

    ARIA2_INFO_HASH=$(jq -r '.result.infoHash // empty' <<< "$resp" 2>/dev/null || true)
    ARIA2_TASK_DIR=$(jq -r '.result.dir // empty' <<< "$resp" 2>/dev/null || true)
    ARIA2_TASK_DIR="${ARIA2_TASK_DIR%/}"
}

fetch_task_metadata

#################################
# RESOLVE & VALIDATE TARGET PATH
#################################
if [ "$FILE_NUM" = "1" ]; then
    FINAL_TARGET="$DOWNLOAD_PATH"
elif [ -n "$ARIA2_TASK_DIR" ] && { [ "$ARIA2_TASK_DIR" = "/downloads" ] || [[ "$ARIA2_TASK_DIR" == /downloads/* ]]; } && [[ "$DOWNLOAD_PATH" == "${ARIA2_TASK_DIR}/"* ]]; then
    REL_FROM_DIR="${DOWNLOAD_PATH#"${ARIA2_TASK_DIR}/"}"
    TASK_ROOT_NAME="${REL_FROM_DIR%%/*}"
    FINAL_TARGET="${ARIA2_TASK_DIR}/${TASK_ROOT_NAME}"
else
    log "[ERROR] Cannot determine multi-file task root without Aria2 RPC dir — keeping local files for: $DOWNLOAD_PATH"
    exit 1
fi

REL_TARGET="${FINAL_TARGET#/downloads/}"
TOP_NAME="$(basename "$FINAL_TARGET")"
PARENT_DIR="$(dirname "$FINAL_TARGET")"

if [ -z "$REL_TARGET" ] || [ -z "$TOP_NAME" ] || [ "$TOP_NAME" = "." ] || [ "$TOP_NAME" = ".." ] || [ "$FINAL_TARGET" = "/downloads" ] || [ "$FINAL_TARGET" = "/downloads/" ]; then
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
    log "[INFO] Download still in progress ($ARIA2_CONTROL_COUNT control files remaining). Skipping upload for: $REL_TARGET"
    exit 0
fi

#################################
# RESOLVE .TORRENT METADATA (for post-upload cleanup)
#################################
resolve_torrent_file() {
    local delete_setting="true"
    if [ -f "$SCRIPT_CONF" ]; then
        delete_setting="$(grep -m1 '^delete-dot-torrent=' "$SCRIPT_CONF" | cut -d= -f2- | tr -d '[:space:]' || true)"
        [ -z "$delete_setting" ] && delete_setting="true"
    fi
    case "$delete_setting" in
        true|normal|enhanced) ;;
        *) return 0 ;;
    esac

    if [[ ! "$ARIA2_INFO_HASH" =~ ^[0-9a-fA-F]{40}([0-9a-fA-F]{24})?$ ]]; then
        return 0
    fi

    local dl_dir="${ARIA2_TASK_DIR:-/downloads}"
    local candidate="${dl_dir}/${ARIA2_INFO_HASH}.torrent"
    local candidate_lower="${dl_dir}/${ARIA2_INFO_HASH,,}.torrent"
    if [ -f "$candidate" ]; then
        TORRENT_FILE="$candidate"
    elif [ -f "$candidate_lower" ]; then
        TORRENT_FILE="$candidate_lower"
    fi
}

resolve_torrent_file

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

stop_rclone_job() {
    local job_id="$1"
    local stop_payload
    stop_payload=$(jq -n --argjson jobid "$job_id" '{jobid:$jobid}')
    curl -fsS --connect-timeout "$CURL_CONNECT_TIMEOUT" --max-time 10 \
        -u "$RCLONE_AUTH" \
        -H "Content-Type: application/json" \
        --data-binary "$stop_payload" \
        "$RCLONE_RC_URL/job/stop" >/dev/null 2>&1 || true
}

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
            DEST_PATH="${REMOTE_DEST}${REL_TARGET}"
        else
            DEST_PATH="${REMOTE_DEST}/${REL_TARGET}"
        fi
        JSON_PAYLOAD=$(jq -n \
            --arg srcFs "$FINAL_TARGET" \
            --arg dstFs "$DEST_PATH" \
            --argjson _async true \
            '{srcFs:$srcFs,dstFs:$dstFs,_async:$_async}')
    else
        OPERATION="operations/copyfile"
        JSON_PAYLOAD=$(jq -n \
            --arg srcFs "$PARENT_DIR" \
            --arg srcRemote "$TOP_NAME" \
            --arg dstFs "$REMOTE_DEST" \
            --arg dstRemote "$REL_TARGET" \
            --argjson _async true \
            '{srcFs:$srcFs,srcRemote:$srcRemote,dstFs:$dstFs,dstRemote:$dstRemote,_async:$_async}')
    fi

    # Start job with backoff
    while [ "$ATTEMPT" -le "$MAX_START_RETRIES" ]; do
        RESPONSE=$(curl -fsS --connect-timeout "$CURL_CONNECT_TIMEOUT" --max-time "$CURL_START_MAX_TIME" \
            -u "$RCLONE_AUTH" \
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
        STATUS=$(curl -fsS --connect-timeout "$CURL_CONNECT_TIMEOUT" --max-time "$CURL_STATUS_MAX_TIME" \
            -u "$RCLONE_AUTH" \
            -H "Content-Type: application/json" \
            --data-binary "$STATUS_PAYLOAD" \
            "$RCLONE_RC_URL/job/status" 2>/dev/null || true)

        if [ -z "$STATUS" ]; then
            POLL_FAILURES=$((POLL_FAILURES + 1))
            if [ "$POLL_FAILURES" -ge "$MAX_POLL_FAILURES" ]; then
                log "[ERROR] Lost contact with rclone job $JOB_ID after ${POLL_FAILURES} consecutive poll failures"
                stop_rclone_job "$JOB_ID"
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
            stop_rclone_job "$JOB_ID"
            return 1
        fi

        NOW=$(date +%s)
        if [ $((NOW - START_TIME)) -gt "$MAX_POLL_TIME" ]; then
            log "[ERROR] Upload to $REMOTE_DEST timed out after ${MAX_POLL_TIME}s"
            stop_rclone_job "$JOB_ID"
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
TARGET_BYTES="$(get_target_bytes "$FINAL_TARGET")"
TARGET_BYTES="${TARGET_BYTES:-0}"
FAILED_DESTS=()
LAST_UPLOAD_ERROR=""

for DEST in "${CLEAN_DESTS[@]}"; do
    log "[INFO] Uploading to: $DEST"

    UPLOAD_ATTEMPT=1
    DEST_SUCCESS=false
    DEST_START=$(date +%s)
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

    DEST_END=$(date +%s)
    DEST_DURATION=$((DEST_END - DEST_START))
    [ "$DEST_DURATION" -lt 0 ] && DEST_DURATION=0

    if [ "$DEST_SUCCESS" = true ]; then
        record_history "success" "$DEST" "$TARGET_BYTES" "$DEST_DURATION" ""
    else
        log "[ERROR] Upload to $DEST FAILED after $MAX_UPLOAD_RETRIES attempts"
        LAST_UPLOAD_ERROR="Upload to $DEST failed after $MAX_UPLOAD_RETRIES attempts"
        record_history "failed" "$DEST" "$TARGET_BYTES" "$DEST_DURATION" "$LAST_UPLOAD_ERROR"
        FAILED_DESTS+=("$DEST")
        ALL_SUCCESS=false
    fi
done

if [ "$ALL_SUCCESS" = true ]; then
    log "[SUCCESS] All uploads complete for: $TOP_NAME — cleaning up local files"
    remove_queue_entry
    [ -f "${FINAL_TARGET}.aria2" ] && rm -f "${FINAL_TARGET}.aria2"
    if [ -d "$FINAL_TARGET" ]; then
        find "$FINAL_TARGET" -name "*.aria2" -delete 2>/dev/null || true
    fi
    if [ -n "$TORRENT_FILE" ] && [ -f "$TORRENT_FILE" ]; then
        rm -f "$TORRENT_FILE" && log "[INFO] Removed torrent metadata: $TORRENT_FILE" || log "[WARN] Failed to remove torrent metadata: $TORRENT_FILE"
    fi
    rm -rf "$FINAL_TARGET"
    exit 0
else
    FAILED_JSON=$(printf '%s\n' "${FAILED_DESTS[@]}" | jq -R . | jq -s .)
    upsert_queue_failure "$FAILED_JSON" "$LAST_UPLOAD_ERROR" "$TARGET_BYTES"
    log "[ERROR] Some destinations failed for: $TOP_NAME — local files kept"
    exit 1
fi
