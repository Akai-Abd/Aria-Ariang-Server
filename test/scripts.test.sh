#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0
FAIL=0

pass() { echo "PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "FAIL: $1 — $2" >&2; FAIL=$((FAIL + 1)); }

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

# --- Test 1: backup.sh stages backup under shared /downloads path and uses curl timeouts ---
test_backup_shared_staging_and_timeout() {
    local tdir="$TMP_ROOT/backup"
    mkdir -p "$tdir/bin" "$tdir/downloads" "$tdir/config"
    local log="$tdir/curl_args.log"
    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_CURL_LOG"
if [[ "$*" == *"/operations/list"* ]]; then
    printf '{"list":[{"Name":"aria2.conf.sanitized"}]}\n200\n'
else
    printf '{}\n200\n'
fi
EOF
    chmod +x "$tdir/bin/curl"

    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"","enabled":true}]}' > "$tdir/config/cloud-destinations.json"
    PATH="$tdir/bin:$PATH" MOCK_CURL_LOG="$log" \
        RCLONE_USER=u RCLONE_PASS=p \
        CLOUD_DEST_FILE="$tdir/config/cloud-destinations.json" \
        BACKUP_STAGING_ROOT="$tdir/downloads" \
        bash "$REPO_ROOT/script/backup.sh" >/dev/null 2>&1 || true

    if ! [ -s "$log" ]; then
        fail "backup.sh invokes curl" "curl was not called"
        return
    fi
    local args
    args="$(cat "$log")"
    if [[ "$args" != *"--connect-timeout"* ]] || [[ "$args" != *"--max-time"* ]]; then
        fail "backup.sh sets curl timeouts" "missing --connect-timeout/--max-time in: $args"
        return
    fi
    if [[ "$args" == *"/tmp/aria2-backup."* ]]; then
        fail "backup.sh avoids unshared /tmp" "still staged under /tmp: $args"
        return
    fi
    if [[ "$args" != *"$tdir/downloads/.aria2-backup."* ]]; then
        fail "backup.sh stages under BACKUP_STAGING_ROOT" "unexpected srcFs in: $args"
        return
    fi
    if ! grep -q 'chown -R' "$REPO_ROOT/script/backup.sh"; then
        fail "backup.sh chowns staging dir to PUID:PGID for non-root rclone" "missing chown -R in script/backup.sh"
        return
    fi
    if [[ "$args" != *"/operations/list"* ]]; then
        fail "backup.sh verifies uploaded files exist on remote" "missing /operations/list check"
        return
    fi
    pass "backup.sh stages under shared path, chowns for rclone, sets timeouts, and verifies upload"
}

# --- Test 2: script/core DELETE_TORRENT_FILES handles multiple files and spaces ---
test_core_delete_multiple_torrents_with_spaces() {
    local tdir="$TMP_ROOT/core_torrents"
    mkdir -p "$tdir/dl" "$tdir/cfg"
    touch "$tdir/dl/keep one.torrent"
    touch "$tdir/dl/remove two.torrent"
    touch "$tdir/dl/remove_three.torrent"
    echo "gid=1 remove keep one" > "$tdir/cfg/aria2.session"

    bash -c '
        source "$1"
        ARIA2_SESSION="$2"
        DOWNLOAD_DIR="$3"
        SAVE_SESSION_INTERVAL=-1
        DELETE_TORRENT_FILES
    ' _ "$REPO_ROOT/script/core" "$tdir/cfg/aria2.session" "$tdir/dl" >/dev/null 2>&1 || true

    if [ ! -f "$tdir/dl/keep one.torrent" ]; then
        fail "core DELETE_TORRENT_FILES keeps active torrent with spaces" "keep one.torrent was deleted"
        return
    fi
    if [ -f "$tdir/dl/remove two.torrent" ] || [ -f "$tdir/dl/remove_three.torrent" ]; then
        fail "core DELETE_TORRENT_FILES removes stale torrents" "remaining: $(ls "$tdir/dl")"
        return
    fi
    pass "core DELETE_TORRENT_FILES handles multiple files and spaces"
}

# --- Test 3: script/core RPC_TASK_INFO escapes quotes in RPC_SECRET and sets curl timeouts ---
test_core_rpc_escaping_and_timeout() {
    local tdir="$TMP_ROOT/core_rpc"
    mkdir -p "$tdir/bin"
    local log="$tdir/curl_args.log"
    local payload_log="$tdir/payload.log"
    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_CURL_LOG"
while [ $# -gt 0 ]; do
    case "$1" in
        -fsSd|-kfsSd) printf '%s' "$2" > "$MOCK_PAYLOAD_LOG"; shift 2 ;;
        *) shift ;;
    esac
done
printf '{"result":{"status":"removed"}}\n'
EOF
    chmod +x "$tdir/bin/curl"

    PATH="$tdir/bin:$PATH" MOCK_CURL_LOG="$log" MOCK_PAYLOAD_LOG="$payload_log" bash -c '
        source "$1"
        RPC_SECRET="sec\"ret\\123"
        TASK_GID="abcdef1234567890"
        RPC_ADDRESS="127.0.0.1:6800/jsonrpc"
        RPC_TASK_INFO >/dev/null
    ' _ "$REPO_ROOT/script/core" >/dev/null 2>&1 || true

    local args
    args="$(cat "$log")"
    if [[ "$args" != *"--connect-timeout"* ]] || [[ "$args" != *"--max-time"* ]]; then
        fail "core RPC_TASK_INFO sets curl timeouts" "missing timeouts in: $args"
        return
    fi
    local payload
    payload="$(cat "$payload_log" 2>/dev/null || true)"
    if ! printf '%s' "$payload" | jq -e '.params[0] == "token:sec\"ret\\123"' >/dev/null 2>&1; then
        fail "core RPC_TASK_INFO produces valid escaped JSON" "bad payload: $payload"
        return
    fi
    pass "core RPC_TASK_INFO escapes RPC_SECRET and sets curl timeouts"
}

# --- Test 4: upload.sh stops stale rclone job before retrying after poll failures ---
test_upload_stops_stale_job_on_retry() {
    local tdir="$TMP_ROOT/upload_stop"
    mkdir -p "$tdir/bin" "$tdir/cfg" "$tdir/dl"
    local calls="$tdir/calls.log"
    local start_count="$tdir/start_count"
    echo "0" > "$start_count"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$MOCK_CALLS"
if [[ "$*" == *"/operations/copyfile"* ]]; then
    c=$(cat "$MOCK_START_COUNT")
    c=$((c + 1))
    echo "$c" > "$MOCK_START_COUNT"
    echo "{\"jobid\":$((100 + c))}"
    exit 0
fi
if [[ "$*" == *"/job/status"* ]]; then
    c=$(cat "$MOCK_START_COUNT")
    if [ "$c" -eq 1 ]; then
        # Simulate lost contact for attempt 1
        exit 28
    fi
    echo '{"finished":true,"success":true}'
    exit 0
fi
if [[ "$*" == *"/job/stop"* ]]; then
    echo '{}'
    exit 0
fi
exit 0
EOF
    chmod +x "$tdir/bin/curl"

    # Provide a local fake sleep so retries run instantly
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    # Use a temp copy of upload.sh pointing /downloads at $tdir/dl
    sed "s|/downloads|$tdir/dl|g" "$REPO_ROOT/script/upload.sh" > "$tdir/upload.sh"
    chmod +x "$tdir/upload.sh"
    echo "data" > "$tdir/dl/sample.bin"
    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"","enabled":true}]}' > "$tdir/cfg/cloud-destinations.json"
    touch "$tdir/cfg/upload.log" "$tdir/cfg/script.conf" "$tdir/cfg/aria2.conf"

    PATH="$tdir/bin:$PATH" \
        MOCK_CALLS="$calls" MOCK_START_COUNT="$start_count" \
        RCLONE_USER=u RCLONE_PASS=p \
        CLOUD_DEST_FILE="$tdir/cfg/cloud-destinations.json" \
        ARIA2_CONF="$tdir/cfg/aria2.conf" \
        SCRIPT_CONF="$tdir/cfg/script.conf" \
        LOG_FILE="$tdir/cfg/upload.log" \
        LOCK_FILE="$tdir/cfg/upload.lock" \
        STABILITY_WAIT=0 POLL_INTERVAL=0 \
        bash "$tdir/upload.sh" "" 1 "$tdir/dl/sample.bin" >/dev/null 2>&1 || true

    if ! grep -q '/job/stop' "$calls"; then
        fail "upload.sh calls job/stop before retrying failed poll" "no /job/stop call recorded"
        return
    fi
    if [ -e "$tdir/dl/sample.bin" ]; then
        fail "upload.sh removes local file after retry succeeds" "sample.bin still exists"
        return
    fi
    pass "upload.sh stops stale job on retry and cleans up after success"
}

# --- Test 5: upload.sh keeps local file when any destination fails ---
test_upload_keeps_file_on_failure() {
    local tdir="$TMP_ROOT/upload_keep"
    mkdir -p "$tdir/bin" "$tdir/cfg" "$tdir/dl"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"/operations/copyfile"* ]]; then
    echo '{"jobid":42}'
    exit 0
fi
if [[ "$*" == *"/job/status"* ]]; then
    echo '{"finished":true,"success":false,"error":"quota exceeded"}'
    exit 0
fi
exit 0
EOF
    chmod +x "$tdir/bin/curl"
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    sed "s|/downloads|$tdir/dl|g" "$REPO_ROOT/script/upload.sh" > "$tdir/upload.sh"
    chmod +x "$tdir/upload.sh"
    echo "important" > "$tdir/dl/keep.bin"
    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"","enabled":true}]}' > "$tdir/cfg/cloud-destinations.json"
    touch "$tdir/cfg/upload.log" "$tdir/cfg/script.conf" "$tdir/cfg/aria2.conf"

    set +e
    PATH="$tdir/bin:$PATH" \
        RCLONE_USER=u RCLONE_PASS=p \
        CLOUD_DEST_FILE="$tdir/cfg/cloud-destinations.json" \
        ARIA2_CONF="$tdir/cfg/aria2.conf" \
        SCRIPT_CONF="$tdir/cfg/script.conf" \
        LOG_FILE="$tdir/cfg/upload.log" \
        LOCK_FILE="$tdir/cfg/upload.lock" \
        STABILITY_WAIT=0 POLL_INTERVAL=0 \
        bash "$tdir/upload.sh" "" 1 "$tdir/dl/keep.bin" >/dev/null 2>&1
    rc=$?
    set -e

    if [ "$rc" -eq 0 ]; then
        fail "upload.sh exits non-zero on failure" "exited 0"
        return
    fi
    if [ ! -f "$tdir/dl/keep.bin" ]; then
        fail "upload.sh keeps local file on failure" "keep.bin was deleted"
        return
    fi
    pass "upload.sh keeps local file when upload fails"
}

# --- Test 6: upload.sh rotates log only after acquiring flock ---
test_upload_rotates_after_lock() {
    local rot_line lock_line
    rot_line="$(grep -n '^rotate_log$' "$REPO_ROOT/script/upload.sh" | head -n1 | cut -d: -f1)"
    lock_line="$(grep -n 'Lock acquired' "$REPO_ROOT/script/upload.sh" | head -n1 | cut -d: -f1)"
    if [ -z "$rot_line" ] || [ -z "$lock_line" ] || [ "$rot_line" -lt "$lock_line" ]; then
        fail "upload.sh runs rotate_log after acquiring lock" "rotate_log line=${rot_line:-none}, lock line=${lock_line:-none}"
        return
    fi
    pass "upload.sh runs rotate_log after acquiring lock"
}

# --- Test 7: upload.sh single-file download in subfolder uploads/deletes only that file ---
test_upload_subfolder_single_file_preserves_siblings() {
    local tdir="$TMP_ROOT/upload_subfolder_single"
    mkdir -p "$tdir/bin" "$tdir/cfg" "$tdir/dl/movies"
    local calls="$tdir/calls.log"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$MOCK_CALLS"
if [[ "$*" == *"aria2.tellStatus"* ]]; then
    printf '{"result":{"dir":"%s/movies"}}\n' "$MOCK_DL_ROOT"
    exit 0
fi
if [[ "$*" == *"/operations/copyfile"* ]]; then
    echo '{"jobid":77}'
    exit 0
fi
if [[ "$*" == *"/job/status"* ]]; then
    echo '{"finished":true,"success":true}'
    exit 0
fi
echo '{}'
exit 0
EOF
    chmod +x "$tdir/bin/curl"
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    sed "s|/downloads|$tdir/dl|g" "$REPO_ROOT/script/upload.sh" > "$tdir/upload.sh"
    chmod +x "$tdir/upload.sh"
    echo "done" > "$tdir/dl/movies/done.mkv"
    echo "keep-me" > "$tdir/dl/movies/sibling.mkv"
    echo "partial" > "$tdir/dl/movies/sibling.mkv.aria2"
    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"media","enabled":true}]}' > "$tdir/cfg/cloud-destinations.json"
    touch "$tdir/cfg/upload.log" "$tdir/cfg/script.conf" "$tdir/cfg/aria2.conf"

    PATH="$tdir/bin:$PATH" \
        MOCK_CALLS="$calls" MOCK_DL_ROOT="$tdir/dl" \
        RCLONE_USER=u RCLONE_PASS=p \
        ARIA2_RPC_URL="http://127.0.0.1:6800/jsonrpc" \
        CLOUD_DEST_FILE="$tdir/cfg/cloud-destinations.json" \
        ARIA2_CONF="$tdir/cfg/aria2.conf" \
        SCRIPT_CONF="$tdir/cfg/script.conf" \
        LOG_FILE="$tdir/cfg/upload.log" \
        LOCK_FILE="$tdir/cfg/upload.lock" \
        STABILITY_WAIT=0 POLL_INTERVAL=0 \
        bash "$tdir/upload.sh" "gid1" 1 "$tdir/dl/movies/done.mkv" >/dev/null 2>&1 || true

    if [ ! -f "$tdir/dl/movies/sibling.mkv" ] || [ ! -f "$tdir/dl/movies/sibling.mkv.aria2" ]; then
        fail "upload.sh preserves sibling files in subfolder" "sibling files in $tdir/dl/movies were deleted"
        return
    fi
    if [ -e "$tdir/dl/movies/done.mkv" ]; then
        fail "upload.sh removes completed single file in subfolder" "done.mkv still exists"
        return
    fi
    if ! grep -q '/operations/copyfile' "$calls"; then
        fail "upload.sh uses operations/copyfile for single file in subfolder" "did not call /operations/copyfile: $(cat "$calls")"
        return
    fi
    if ! grep -Eq '"dstRemote":[[:space:]]*"movies/done\.mkv"' "$calls"; then
        fail "upload.sh preserves relative subfolder in dstRemote" "missing dstRemote movies/done.mkv in: $(cat "$calls")"
        return
    fi
    pass "upload.sh uploads and deletes only the target single file in a subfolder"
}

# --- Test 8: upload.sh multi-file torrent in subfolder uses aria2 dir and preserves siblings ---
test_upload_subfolder_multifile_preserves_siblings() {
    local tdir="$TMP_ROOT/upload_subfolder_multi"
    mkdir -p "$tdir/bin" "$tdir/cfg" "$tdir/dl/movies/MyRelease/sub"
    local calls="$tdir/calls.log"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$MOCK_CALLS"
if [[ "$*" == *"aria2.tellStatus"* ]]; then
    printf '{"result":{"dir":"%s/movies"}}\n' "$MOCK_DL_ROOT"
    exit 0
fi
if [[ "$*" == *"/sync/copy"* ]]; then
    echo '{"jobid":88}'
    exit 0
fi
if [[ "$*" == *"/job/status"* ]]; then
    echo '{"finished":true,"success":true}'
    exit 0
fi
echo '{}'
exit 0
EOF
    chmod +x "$tdir/bin/curl"
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    sed "s|/downloads|$tdir/dl|g" "$REPO_ROOT/script/upload.sh" > "$tdir/upload.sh"
    chmod +x "$tdir/upload.sh"
    echo "part1" > "$tdir/dl/movies/MyRelease/sub/ep1.mkv"
    echo "keep-me" > "$tdir/dl/movies/other.mkv"
    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"media","enabled":true}]}' > "$tdir/cfg/cloud-destinations.json"
    touch "$tdir/cfg/upload.log" "$tdir/cfg/script.conf" "$tdir/cfg/aria2.conf"

    PATH="$tdir/bin:$PATH" \
        MOCK_CALLS="$calls" MOCK_DL_ROOT="$tdir/dl" \
        RCLONE_USER=u RCLONE_PASS=p \
        ARIA2_RPC_URL="http://127.0.0.1:6800/jsonrpc" \
        CLOUD_DEST_FILE="$tdir/cfg/cloud-destinations.json" \
        ARIA2_CONF="$tdir/cfg/aria2.conf" \
        SCRIPT_CONF="$tdir/cfg/script.conf" \
        LOG_FILE="$tdir/cfg/upload.log" \
        LOCK_FILE="$tdir/cfg/upload.lock" \
        STABILITY_WAIT=0 POLL_INTERVAL=0 \
        bash "$tdir/upload.sh" "gid2" 2 "$tdir/dl/movies/MyRelease/sub/ep1.mkv" >/dev/null 2>&1 || true

    if [ ! -f "$tdir/dl/movies/other.mkv" ]; then
        fail "upload.sh preserves sibling files for multi-file torrent in subfolder" "other.mkv was deleted"
        return
    fi
    if [ -e "$tdir/dl/movies/MyRelease" ]; then
        fail "upload.sh removes completed multi-file torrent folder in subfolder" "MyRelease still exists"
        return
    fi
    if ! grep -Eq '"dstFs":[[:space:]]*"gdrive:media/movies/MyRelease"' "$calls"; then
        fail "upload.sh preserves subfolder path in dstFs for multi-file torrent" "missing dstFs gdrive:media/movies/MyRelease in: $(cat "$calls")"
        return
    fi
    pass "upload.sh targets only the multi-file torrent root inside a subfolder"
}

# --- Test 9: upload.sh keeps files if multi-file task root cannot be resolved (no RPC dir) ---
test_upload_multifile_without_rpc_keeps_files() {
    local tdir="$TMP_ROOT/upload_multifile_norpc"
    mkdir -p "$tdir/bin" "$tdir/cfg" "$tdir/dl/movies/MyRelease"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
exit 7
EOF
    chmod +x "$tdir/bin/curl"

    sed "s|/downloads|$tdir/dl|g" "$REPO_ROOT/script/upload.sh" > "$tdir/upload.sh"
    chmod +x "$tdir/upload.sh"
    echo "part1" > "$tdir/dl/movies/MyRelease/ep1.mkv"
    echo "keep-me" > "$tdir/dl/movies/other.mkv"
    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"media","enabled":true}]}' > "$tdir/cfg/cloud-destinations.json"
    touch "$tdir/cfg/upload.log" "$tdir/cfg/script.conf" "$tdir/cfg/aria2.conf"

    set +e
    PATH="$tdir/bin:$PATH" \
        RCLONE_USER=u RCLONE_PASS=p \
        ARIA2_RPC_URL="http://127.0.0.1:6800/jsonrpc" \
        CLOUD_DEST_FILE="$tdir/cfg/cloud-destinations.json" \
        ARIA2_CONF="$tdir/cfg/aria2.conf" \
        SCRIPT_CONF="$tdir/cfg/script.conf" \
        LOG_FILE="$tdir/cfg/upload.log" \
        LOCK_FILE="$tdir/cfg/upload.lock" \
        STABILITY_WAIT=0 POLL_INTERVAL=0 \
        bash "$tdir/upload.sh" "gid3" 2 "$tdir/dl/movies/MyRelease/ep1.mkv" >/dev/null 2>&1
    rc=$?
    set -e

    if [ "$rc" -eq 0 ]; then
        fail "upload.sh exits non-zero when multi-file RPC dir unavailable" "exited 0"
        return
    fi
    if [ ! -f "$tdir/dl/movies/other.mkv" ] || [ ! -f "$tdir/dl/movies/MyRelease/ep1.mkv" ]; then
        fail "upload.sh preserves files when multi-file RPC dir unavailable" "files were deleted"
        return
    fi
    pass "upload.sh keeps local files when multi-file task root cannot be resolved"
}

# --- Test 10: upload.sh records failed upload in queue + history.jsonl ---
test_upload_records_failure_queue_and_history() {
    local tdir="$TMP_ROOT/upload_queue_fail"
    mkdir -p "$tdir/bin" "$tdir/cfg" "$tdir/dl"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"/operations/copyfile"* ]]; then
    echo '{"jobid":91}'
    exit 0
fi
if [[ "$*" == *"/job/status"* ]]; then
    echo '{"finished":true,"success":false,"error":"quota exceeded"}'
    exit 0
fi
exit 0
EOF
    chmod +x "$tdir/bin/curl"
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    sed "s|/downloads|$tdir/dl|g" "$REPO_ROOT/script/upload.sh" > "$tdir/upload.sh"
    chmod +x "$tdir/upload.sh"
    echo "hello world" > "$tdir/dl/fail.bin"
    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"media","enabled":true}]}' > "$tdir/cfg/cloud-destinations.json"
    touch "$tdir/cfg/upload.log" "$tdir/cfg/script.conf" "$tdir/cfg/aria2.conf"

    PATH="$tdir/bin:$PATH" \
        RCLONE_USER=u RCLONE_PASS=p \
        CLOUD_DEST_FILE="$tdir/cfg/cloud-destinations.json" \
        ARIA2_CONF="$tdir/cfg/aria2.conf" \
        SCRIPT_CONF="$tdir/cfg/script.conf" \
        LOG_FILE="$tdir/cfg/upload.log" \
        LOCK_FILE="$tdir/cfg/upload.lock" \
        UPLOAD_QUEUE_FILE="$tdir/cfg/upload-queue.json" \
        HISTORY_FILE="$tdir/cfg/history.jsonl" \
        STABILITY_WAIT=0 POLL_INTERVAL=0 \
        bash "$tdir/upload.sh" "" 1 "$tdir/dl/fail.bin" >/dev/null 2>&1 || true

    if ! [ -s "$tdir/cfg/upload-queue.json" ] || ! jq -e '.items | length == 1 and .[0].relPath == "fail.bin"' "$tdir/cfg/upload-queue.json" >/dev/null 2>&1; then
        fail "upload.sh records failed upload in upload-queue.json" "bad queue: $(cat "$tdir/cfg/upload-queue.json" 2>/dev/null || echo missing)"
        return
    fi
    if ! [ -s "$tdir/cfg/history.jsonl" ] || ! jq -e '.status == "failed" and .name == "fail.bin" and .destination == "gdrive:media"' "$tdir/cfg/history.jsonl" >/dev/null 2>&1; then
        fail "upload.sh appends failed record to history.jsonl" "bad history: $(cat "$tdir/cfg/history.jsonl" 2>/dev/null || echo missing)"
        return
    fi
    pass "upload.sh records failed upload in queue and history ledger"
}

# --- Test 11: upload.sh clears queue entry and records success in history.jsonl ---
test_upload_clears_queue_and_records_success() {
    local tdir="$TMP_ROOT/upload_queue_ok"
    mkdir -p "$tdir/bin" "$tdir/cfg" "$tdir/dl"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"/operations/copyfile"* ]]; then
    echo '{"jobid":92}'
    exit 0
fi
if [[ "$*" == *"/job/status"* ]]; then
    echo '{"finished":true,"success":true}'
    exit 0
fi
exit 0
EOF
    chmod +x "$tdir/bin/curl"
    cat > "$tdir/bin/sleep" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
    chmod +x "$tdir/bin/sleep"

    sed "s|/downloads|$tdir/dl|g" "$REPO_ROOT/script/upload.sh" > "$tdir/upload.sh"
    chmod +x "$tdir/upload.sh"
    echo "hello ok" > "$tdir/dl/ok.bin"
    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"media","enabled":true}]}' > "$tdir/cfg/cloud-destinations.json"
    echo '{"items":[{"relPath":"ok.bin","name":"ok.bin","failedDests":["gdrive:media"],"attempts":1}]}' > "$tdir/cfg/upload-queue.json"
    touch "$tdir/cfg/upload.log" "$tdir/cfg/script.conf" "$tdir/cfg/aria2.conf"

    PATH="$tdir/bin:$PATH" \
        RCLONE_USER=u RCLONE_PASS=p \
        CLOUD_DEST_FILE="$tdir/cfg/cloud-destinations.json" \
        ARIA2_CONF="$tdir/cfg/aria2.conf" \
        SCRIPT_CONF="$tdir/cfg/script.conf" \
        LOG_FILE="$tdir/cfg/upload.log" \
        LOCK_FILE="$tdir/cfg/upload.lock" \
        UPLOAD_QUEUE_FILE="$tdir/cfg/upload-queue.json" \
        HISTORY_FILE="$tdir/cfg/history.jsonl" \
        STABILITY_WAIT=0 POLL_INTERVAL=0 \
        bash "$tdir/upload.sh" "" 1 "$tdir/dl/ok.bin" >/dev/null 2>&1

    if ! jq -e '.items | length == 0' "$tdir/cfg/upload-queue.json" >/dev/null 2>&1; then
        fail "upload.sh clears queue entry on success" "remaining: $(cat "$tdir/cfg/upload-queue.json")"
        return
    fi
    if ! jq -e '.status == "success" and .name == "ok.bin" and .bytes == 9' "$tdir/cfg/history.jsonl" >/dev/null 2>&1; then
        fail "upload.sh records success entry with bytes in history.jsonl" "bad history: $(cat "$tdir/cfg/history.jsonl" 2>/dev/null || echo missing)"
        return
    fi
    pass "upload.sh clears queue entry and records success in history ledger"
}

# --- Test 12: backup.sh prunes only YYYYMMDD snapshots older than BACKUP_KEEP_DAYS ---
test_backup_prunes_old_snapshots() {
    local tdir="$TMP_ROOT/backup_prune"
    mkdir -p "$tdir/bin" "$tdir/downloads" "$tdir/config"
    local log="$tdir/curl_args.log"
    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_CURL_LOG"
if [[ "$*" == *"/operations/list"* ]]; then
    if [[ "$*" == *"Aria2Backups\""* && "$*" != *"Aria2Backups/"* ]]; then
        printf '{"list":[{"Name":"20200101","IsDir":true},{"Name":"20991231","IsDir":true},{"Name":"keep-notes","IsDir":true},{"Name":"readme.txt","IsDir":false}]}\n200\n'
    else
        printf '{"list":[{"Name":"aria2.conf.sanitized"}]}\n200\n'
    fi
else
    printf '{}\n200\n'
fi
EOF
    chmod +x "$tdir/bin/curl"

    echo '{"destinations":[{"name":"GDrive","remote":"gdrive","path":"","enabled":true}]}' > "$tdir/config/cloud-destinations.json"
    PATH="$tdir/bin:$PATH" MOCK_CURL_LOG="$log" \
        RCLONE_USER=u RCLONE_PASS=p \
        BACKUP_KEEP_DAYS=14 \
        CLOUD_DEST_FILE="$tdir/config/cloud-destinations.json" \
        BACKUP_STAGING_ROOT="$tdir/downloads" \
        bash "$REPO_ROOT/script/backup.sh" >/dev/null 2>&1

    if ! grep -q '/operations/purge' "$log"; then
        fail "backup.sh calls operations/purge for old snapshots" "no purge call in: $(cat "$log")"
        return
    fi
    if ! grep -q '20200101' "$log"; then
        fail "backup.sh purges 20200101 snapshot" "missing 20200101 in purge args"
        return
    fi
    if grep -q '20991231' "$log" && grep '/operations/purge' "$log" | grep -q '20991231'; then
        fail "backup.sh keeps newer snapshot 20991231" "20991231 was purged"
        return
    fi
    if grep '/operations/purge' "$log" | grep -q 'keep-notes'; then
        fail "backup.sh ignores non-date folders when pruning" "keep-notes was purged"
        return
    fi
    pass "backup.sh prunes only YYYYMMDD snapshots older than BACKUP_KEEP_DAYS"
}

# --- Test 13: restore.sh lists and restores snapshots with .bak and chmod 600 ---
test_restore_list_and_apply() {
    local tdir="$TMP_ROOT/restore_test"
    mkdir -p "$tdir/bin" "$tdir/config/script" "$tdir/downloads"
    echo "old-script-conf" > "$tdir/config/script.conf"
    echo '{"destinations":[]}' > "$tdir/config/cloud-destinations.json"

    cat > "$tdir/bin/curl" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == *"/operations/list"* ]]; then
    printf '{"list":[{"Name":"20261220","IsDir":true},{"Name":"20261221","IsDir":true},{"Name":"misc","IsDir":true}]}\n200\n'
    exit 0
fi
if [[ "$*" == *"/sync/copy"* ]]; then
    # Extract dstFs local staging directory and write mock restored files
    dst=$(printf '%s\n' "$*" | sed -n 's/.*"dstFs"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
    mkdir -p "$dst"
    echo "restored-script-conf" > "$dst/script.conf"
    echo '{"destinations":[{"name":"Restored","remote":"gdrive","path":"","enabled":true}]}' > "$dst/cloud-destinations.json"
    printf '{}\n200\n'
    exit 0
fi
printf '{}\n200\n'
EOF
    chmod +x "$tdir/bin/curl"

    local list_out
    list_out=$(PATH="$tdir/bin:$PATH" \
        RCLONE_USER=u RCLONE_PASS=p \
        BACKUP_DEST="gdrive:Aria2Backups" \
        CONFIG_DIR="$tdir/config" \
        CLOUD_DEST_FILE="$tdir/config/cloud-destinations.json" \
        RESTORE_STAGING_ROOT="$tdir/downloads" \
        bash "$REPO_ROOT/script/restore.sh" --list 2>&1 || true)

    if ! grep -q '20261221' <<< "$list_out" || grep -q 'misc' <<< "$list_out"; then
        fail "restore.sh --list prints only YYYYMMDD snapshots" "got: $list_out"
        return
    fi

    PATH="$tdir/bin:$PATH" \
        RCLONE_USER=u RCLONE_PASS=p \
        BACKUP_DEST="gdrive:Aria2Backups" \
        CONFIG_DIR="$tdir/config" \
        CLOUD_DEST_FILE="$tdir/config/cloud-destinations.json" \
        RESTORE_STAGING_ROOT="$tdir/downloads" \
        bash "$REPO_ROOT/script/restore.sh" 20261221 --yes >/dev/null 2>&1

    if [ "$(cat "$tdir/config/script.conf")" != "restored-script-conf" ]; then
        fail "restore.sh restores script.conf" "got: $(cat "$tdir/config/script.conf")"
        return
    fi
    if [ ! -f "$tdir/config/script.conf.bak" ] || [ "$(cat "$tdir/config/script.conf.bak")" != "old-script-conf" ]; then
        fail "restore.sh creates .bak before overwriting" "missing or wrong .bak"
        return
    fi
    if [ "$(stat -c '%a' "$tdir/config/script.conf" 2>/dev/null || stat -f '%Lp' "$tdir/config/script.conf")" != "600" ]; then
        fail "restore.sh sets chmod 600 on restored config files" "wrong mode"
        return
    fi
    pass "restore.sh lists YYYYMMDD snapshots and restores safely with .bak and chmod 600"
}

# --- Test 14: setup.sh --local configures HTTP localhost without mTLS or production redirects ---
test_setup_local_mode() {
    local tdir="$TMP_ROOT/setup_local"
    mkdir -p "$tdir/aria2" "$tdir/script"
    cp "$REPO_ROOT/setup.sh" "$REPO_ROOT/.env.example" "$REPO_ROOT/aria2-nginx.conf" "$REPO_ROOT/aria2-nginx.local.conf" "$REPO_ROOT/filebrowser-config.yaml.example" "$tdir/"
    cp "$REPO_ROOT/aria2/aria2.conf.example" "$tdir/aria2/"

    bash "$tdir/setup.sh" --local </dev/null >/dev/null 2>&1

    if ! grep -qx 'DOMAIN=localhost' "$tdir/.env"; then
        fail "setup.sh --local sets DOMAIN=localhost" "$(grep '^DOMAIN=' "$tdir/.env" || echo missing)"
        return
    fi
    if ! grep -qx 'NGINX_CONF=./aria2-nginx.local.conf' "$tdir/.env"; then
        fail "setup.sh --local sets NGINX_CONF=./aria2-nginx.local.conf" "$(grep '^NGINX_CONF=' "$tdir/.env" || echo missing)"
        return
    fi
    if grep -q 'nexly\.dpdns\.org' "$tdir/aria2-nginx.local.conf"; then
        fail "aria2-nginx.local.conf avoids nexly.dpdns.org" "found production domain"
        return
    fi
    if grep -Eq '^[[:space:]]*ssl_verify_client[[:space:]]+on;' "$tdir/aria2-nginx.local.conf"; then
        fail "aria2-nginx.local.conf disables Cloudflare mTLS" "found ssl_verify_client on"
        return
    fi
    if [ -f "$tdir/certs/authenticated_origin_pull_ca.pem" ]; then
        fail "setup.sh --local skips Cloudflare AOP CA download" "AOP CA file exists"
        return
    fi
    for route in '/live/' '/download/' '/portainer/' '/rclone/' '/jsonrpc' '/socket.io/'; do
        if ! grep -q "$route" "$tdir/aria2-nginx.local.conf"; then
            fail "aria2-nginx.local.conf includes $route route" "missing $route"
            return
        fi
    done
    if ! grep -q 'http://rclone.localhost/login' "$tdir/aria2-nginx.local.conf"; then
        fail "aria2-nginx.local.conf redirects /rclone to http://rclone.localhost" "missing redirect"
        return
    fi
    if ! grep -q '^rpc-secret=' "$tdir/aria2/aria2.conf"; then
        fail "setup.sh --local seeds aria2.conf with rpc-secret" "missing rpc-secret"
        return
    fi
    # Idempotent re-run must preserve generated secrets and local mode
    local orig_secret
    orig_secret="$(grep '^RPC_SECRET=' "$tdir/.env")"
    bash "$tdir/setup.sh" </dev/null >/dev/null 2>&1
    if [ "$(grep '^RPC_SECRET=' "$tdir/.env")" != "$orig_secret" ]; then
        fail "setup.sh re-run preserves RPC_SECRET" "secret changed"
        return
    fi
    if ! grep -qx 'NGINX_CONF=./aria2-nginx.local.conf' "$tdir/.env"; then
        fail "setup.sh re-run preserves local NGINX_CONF" "NGINX_CONF changed"
        return
    fi
    pass "setup.sh --local configures clean HTTP localhost mode and is idempotent"
}

# --- Test 15: setup.sh --direct renders active nginx config without mTLS or tracked-file edits ---
test_setup_direct_mode_renders_active_conf() {
    local tdir="$TMP_ROOT/setup_direct"
    mkdir -p "$tdir/aria2" "$tdir/script"
    cp "$REPO_ROOT/setup.sh" "$REPO_ROOT/.env.example" "$REPO_ROOT/aria2-nginx.conf" "$REPO_ROOT/aria2-nginx.local.conf" "$REPO_ROOT/filebrowser-config.yaml.example" "$tdir/"
    cp "$REPO_ROOT/aria2/aria2.conf.example" "$tdir/aria2/"
    local orig_hash
    orig_hash="$(sha256sum "$tdir/aria2-nginx.conf" | awk '{print $1}')"

    bash "$tdir/setup.sh" --direct --domain aria.example.com </dev/null >/dev/null 2>&1

    if ! grep -qx 'DOMAIN=aria.example.com' "$tdir/.env"; then
        fail "setup.sh --direct writes DOMAIN" "$(grep '^DOMAIN=' "$tdir/.env" || echo missing)"
        return
    fi
    if ! grep -qx 'NGINX_CONF=./aria2-nginx.active.conf' "$tdir/.env"; then
        fail "setup.sh --direct writes NGINX_CONF=./aria2-nginx.active.conf" "missing active conf"
        return
    fi
    if grep -q 'nexly\.dpdns\.org' "$tdir/aria2-nginx.active.conf"; then
        fail "setup.sh --direct replaces nexly.dpdns.org" "still contains nexly.dpdns.org"
        return
    fi
    if grep -Eq '^[[:space:]]*ssl_verify_client[[:space:]]+on;' "$tdir/aria2-nginx.active.conf"; then
        fail "setup.sh --direct disables ssl_verify_client" "ssl_verify_client still enabled"
        return
    fi
    if [ "$(sha256sum "$tdir/aria2-nginx.conf" | awk '{print $1}')" != "$orig_hash" ]; then
        fail "setup.sh --direct leaves tracked aria2-nginx.conf untouched" "aria2-nginx.conf modified"
        return
    fi
    if [ ! -f "$tdir/certs/aria2.pem" ] || ! openssl x509 -in "$tdir/certs/aria2.pem" -noout -text | grep -q 'DNS:aria.example.com'; then
        fail "setup.sh --direct generates SAN cert for domain" "missing SAN DNS:aria.example.com"
        return
    fi
    pass "setup.sh --direct renders active config with SAN cert and leaves aria2-nginx.conf intact"
}

# --- Test 16: setup.sh preserves legacy production config on re-run without flags ---
test_setup_preserves_legacy_production_env() {
    local tdir="$TMP_ROOT/setup_legacy"
    mkdir -p "$tdir/aria2" "$tdir/script" "$tdir/certs"
    cp "$REPO_ROOT/setup.sh" "$REPO_ROOT/.env.example" "$REPO_ROOT/aria2-nginx.conf" "$REPO_ROOT/aria2-nginx.local.conf" "$REPO_ROOT/filebrowser-config.yaml.example" "$tdir/"
    cp "$REPO_ROOT/aria2/aria2.conf.example" "$tdir/aria2/"
    touch "$tdir/certs/aria2.key" "$tdir/certs/aria2.pem" "$tdir/certs/authenticated_origin_pull_ca.pem"
    cat > "$tdir/.env" <<'EOF'
RPC_SECRET=legacysecret123456
RCLONE_USER=admin
RCLONE_PASS=legacypass123456
FB_USER=admin
FB_PASS=legacyfbpass1234
TZ=Asia/Kolkata
PUID=1001
PGID=1001
DOMAIN=prod.example.com
EOF

    bash "$tdir/setup.sh" </dev/null >/dev/null 2>&1

    if grep -q '^NGINX_CONF=./aria2-nginx.local.conf' "$tdir/.env"; then
        fail "setup.sh preserves legacy production setup" "switched existing production .env to local mode"
        return
    fi
    if ! grep -qx 'DOMAIN=prod.example.com' "$tdir/.env"; then
        fail "setup.sh preserves legacy DOMAIN" "DOMAIN changed"
        return
    fi
    pass "setup.sh preserves legacy production .env without clobbering Nginx config"
}

test_backup_shared_staging_and_timeout
test_core_delete_multiple_torrents_with_spaces
test_core_rpc_escaping_and_timeout
test_upload_stops_stale_job_on_retry
test_upload_keeps_file_on_failure
test_upload_rotates_after_lock
test_upload_subfolder_single_file_preserves_siblings
test_upload_subfolder_multifile_preserves_siblings
test_upload_multifile_without_rpc_keeps_files
test_upload_records_failure_queue_and_history
test_upload_clears_queue_and_records_success
test_backup_prunes_old_snapshots
test_restore_list_and_apply
test_setup_local_mode
test_setup_direct_mode_renders_active_conf
test_setup_preserves_legacy_production_env

echo "---"
echo "Passed: $PASS  Failed: $FAIL"
[ "$FAIL" -eq 0 ]
