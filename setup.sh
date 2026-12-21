#!/usr/bin/env bash
# ==============================================================================
# Aria-AriaNg Server — Pre-Flight Initialization Script (setup.sh)
# Pre-creates required bind mounts, generates strong default secrets when .env
# is newly created, sets least-privilege permissions, and initializes DBs.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

read_env_var() {
    local key="$1"
    if [ -f ".env" ]; then
        grep -E "^${key}=" .env | head -n 1 | cut -d '=' -f2- | tr -d '"' || true
    fi
}

gen_secret() {
    if command -v openssl >/dev/null 2>&1; then
        openssl rand -hex 16
    else
        head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n'
    fi
}

set_env_var() {
    local key="$1"
    local value="$2"
    awk -v k="$key" -v v="$value" '
        index($0, k "=") == 1 { print k "=" v; done=1; next }
        { print }
        END { if (!done) print k "=" v }
    ' .env > .env.tmp
    mv .env.tmp .env
}

TARGET_UID="${SUDO_UID:-$(id -u)}"
TARGET_GID="${SUDO_GID:-$(id -g)}"

echo "🔧 [1/6] Ensuring directory structure..."
mkdir -p certs downloads aria2 rclone script filebrowser-data

echo "📁 [2/6] Fixing Docker bind-mount targets..."
# Docker creates missing host mount paths as directories if they don't exist.
if [ -d "aria2/upload.log" ]; then
    echo "  ⚠️ Found aria2/upload.log as directory. Removing..."
    rm -rf "aria2/upload.log"
fi
[ ! -f "aria2/upload.log" ] && touch "aria2/upload.log"
[ ! -f "aria2/history.jsonl" ] && touch "aria2/history.jsonl"
[ ! -f "aria2/backup.log" ] && touch "aria2/backup.log"
[ ! -f "aria2/tracker.log" ] && touch "aria2/tracker.log"
if [ ! -s "aria2/upload-queue.json" ]; then
    echo '{"items":[]}' > "aria2/upload-queue.json"
fi

if [ ! -s "cloud-destinations.json" ]; then
    echo '{"destinations":[]}' > "cloud-destinations.json"
fi

echo "🔐 [3/6] Configuring Environment & Credentials..."
if [ ! -f ".env" ]; then
    if [ -f ".env.example" ]; then
        echo "  → Copying .env.example to .env with generated strong secrets..."
        cp .env.example .env
        set_env_var PUID "$TARGET_UID"
        set_env_var PGID "$TARGET_GID"
        set_env_var RPC_SECRET "$(gen_secret)"
        set_env_var RCLONE_PASS "$(gen_secret)"
        set_env_var FB_PASS "$(gen_secret)"
        echo "  → Review generated credentials in .env (mode 600)."
    else
        echo "ERROR: .env and .env.example are both missing." >&2
        exit 1
    fi
fi

RPC_SECRET=$(read_env_var RPC_SECRET)
FB_USER=$(read_env_var FB_USER)
FB_PASS=$(read_env_var FB_PASS)
RCLONE_PASS=$(read_env_var RCLONE_PASS)
DOMAIN=$(read_env_var DOMAIN)

FB_USER="${FB_USER:-admin}"
DOMAIN="${DOMAIN:-nexly.dpdns.org}"

if [ -z "$RPC_SECRET" ] || [ -z "$RCLONE_PASS" ] || [ -z "$FB_PASS" ]; then
    echo "ERROR: RPC_SECRET, RCLONE_PASS, and FB_PASS must all be set in .env." >&2
    exit 1
fi
if [ "$RPC_SECRET" = "changeme" ] || [ "$RCLONE_PASS" = "changeme" ] || [ "$FB_PASS" = "changeme" ]; then
    echo "ERROR: Replace 'changeme' values in .env before running setup.sh." >&2
    exit 1
fi

# Seed aria2/aria2.conf from example if missing, injecting RPC_SECRET
if [ ! -f "aria2/aria2.conf" ] && [ -f "aria2/aria2.conf.example" ]; then
    echo "  → Creating aria2/aria2.conf from aria2/aria2.conf.example..."
    cp aria2/aria2.conf.example aria2/aria2.conf
    awk -v s="rpc-secret=${RPC_SECRET}" '
        /^rpc-secret=/ { if (!done) { print s; done=1 } next }
        { print }
        END { if (!done) print s }
    ' aria2/aria2.conf > aria2/aria2.conf.tmp
    mv aria2/aria2.conf.tmp aria2/aria2.conf
fi

# Create .htpasswd only when HTTP Basic Auth is enabled in aria2-nginx.conf (Part C non-Cloudflare setup)
if [ ! -f ".htpasswd" ] && grep -Eq '^[[:space:]]*auth_basic_user_file' aria2-nginx.conf 2>/dev/null; then
    echo "  → Generating .htpasswd for user '${FB_USER}'..."
    if command -v htpasswd >/dev/null 2>&1; then
        htpasswd -cb .htpasswd "$FB_USER" "$FB_PASS"
    else
        PASS_HASH=$(openssl passwd -apr1 "$FB_PASS")
        echo "${FB_USER}:${PASS_HASH}" > .htpasswd
    fi
fi

# Generate self-signed SSL cert if missing (replace with Cloudflare Origin CA or Let's Encrypt)
if [ ! -f "certs/aria2.key" ] || [ ! -f "certs/aria2.pem" ]; then
    echo "  → Generating self-signed SSL certificate for '${DOMAIN}'..."
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout certs/aria2.key -out certs/aria2.pem \
        -subj "/CN=${DOMAIN}" 2>/dev/null
fi

# Fetch Cloudflare Authenticated Origin Pulls CA if missing and enabled in aria2-nginx.conf
AOP_CA="certs/authenticated_origin_pull_ca.pem"
AOP_CA_URL="https://developers.cloudflare.com/ssl/static/authenticated_origin_pull_ca.pem"
if [ ! -f "$AOP_CA" ] && grep -Eq '^[[:space:]]*ssl_client_certificate[[:space:]]+/etc/nginx/certs/authenticated_origin_pull_ca\.pem;' aria2-nginx.conf 2>/dev/null; then
    echo "  → Fetching Cloudflare Authenticated Origin Pulls CA certificate..."
    AOP_TMP="${AOP_CA}.tmp"
    if command -v curl >/dev/null 2>&1 \
        && curl -fsSL --connect-timeout 10 --max-time 30 "$AOP_CA_URL" -o "$AOP_TMP" \
        && openssl x509 -in "$AOP_TMP" -noout >/dev/null 2>&1; then
        mv "$AOP_TMP" "$AOP_CA"
        chmod 644 "$AOP_CA"
    else
        rm -f "$AOP_TMP"
        echo "  ⚠️ Could not download $AOP_CA (required by aria2-nginx.conf)." >&2
        echo "     Before starting nginx-proxy, either download it manually:" >&2
        echo "       curl -fsSL $AOP_CA_URL -o $AOP_CA" >&2
        echo "     or comment out ssl_client_certificate / ssl_verify_client in aria2-nginx.conf (local/non-Cloudflare)." >&2
    fi
fi

if [ -f "docker-compose.override.yml" ]; then
    echo "  ⚠️ Note: docker-compose.override.yml exists (local builds enabled)."
    echo "     Remove or pass '-f docker-compose.yml' on production servers to pull Docker Hub images."
fi

echo "🗄️ [4/6] Initializing FileBrowser Quantum config..."
if [ ! -f "filebrowser-data/config.yaml" ] && [ -f "filebrowser-config.yaml.example" ]; then
    echo "  → Creating filebrowser-data/config.yaml from filebrowser-config.yaml.example..."
    cp filebrowser-config.yaml.example filebrowser-data/config.yaml
    FB_USER_ESC=$(printf '%s' "$FB_USER" | sed 's/\\/\\\\/g; s/"/\\"/g')
    FB_PASS_ESC=$(printf '%s' "$FB_PASS" | sed 's/\\/\\\\/g; s/"/\\"/g')
    awk -v u="$FB_USER_ESC" -v p="$FB_PASS_ESC" '
        /^[[:space:]]*adminUsername:/ { print "      adminUsername: \"" u "\""; print "      adminPassword: \"" p "\""; next }
        { print }
    ' filebrowser-data/config.yaml > filebrowser-data/config.yaml.tmp
    mv filebrowser-data/config.yaml.tmp filebrowser-data/config.yaml
fi

echo "🛡️ [5/6] Setting least-privilege directory and file permissions..."
CHOWN_TARGETS=(downloads script aria2 rclone cloud-destinations.json filebrowser-data .env)
[ -f ".htpasswd" ] && CHOWN_TARGETS+=(.htpasswd)
if command -v sudo >/dev/null 2>&1 && [ "$(id -u)" -ne 0 ]; then
    sudo chown -R "${TARGET_UID}:${TARGET_GID}" "${CHOWN_TARGETS[@]}" 2>/dev/null || true
else
    chown -R "${TARGET_UID}:${TARGET_GID}" "${CHOWN_TARGETS[@]}" 2>/dev/null || true
fi

chmod 750 downloads aria2 rclone filebrowser-data
chmod 755 script
chmod 600 .env aria2/upload.log aria2/history.jsonl aria2/backup.log aria2/tracker.log aria2/upload-queue.json
[ -f "filebrowser-data/config.yaml" ] && chmod 600 filebrowser-data/config.yaml
[ -f "filebrowser-data/filebrowser.sqlite" ] && chmod 600 filebrowser-data/filebrowser.sqlite
[ -f ".htpasswd" ] && chmod 644 .htpasswd
chmod 644 cloud-destinations.json
[ -f "rclone/rclone.conf" ] && chmod 600 rclone/rclone.conf
[ -f "aria2/aria2.conf" ] && chmod 600 aria2/aria2.conf
[ -f "certs/aria2.key" ] && chmod 600 certs/aria2.key

echo "✅ [6/6] Pre-flight initialization complete!"
echo "You can now run: docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d --remove-orphans"
