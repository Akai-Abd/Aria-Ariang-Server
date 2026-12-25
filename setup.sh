#!/usr/bin/env bash
# ==============================================================================
# Aria-AriaNg Server — Pre-Flight Initialization Script (setup.sh)
# Pre-creates required bind mounts, generates strong default secrets when .env
# is newly created, configures Nginx for local HTTP or VPS HTTPS mode, sets
# least-privilege permissions, and initializes FileBrowser Quantum.
#
# Usage:
#   ./setup.sh                                   # Interactive (defaults to local HTTP)
#   ./setup.sh --local                           # One-time http://localhost setup (no TLS/mTLS)
#   ./setup.sh --cloudflare --domain aria.ex.com # VPS behind Cloudflare (HTTPS + AOP mTLS)
#   ./setup.sh --direct --domain aria.ex.com     # Direct VPS (HTTPS, no Cloudflare mTLS)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

CLI_MODE=""
CLI_DOMAIN=""

usage() {
    cat <<'EOF'
Usage: ./setup.sh [OPTIONS]

Options:
  --local                Configure local HTTP mode (http://localhost & http://rclone.localhost)
  --cloudflare           Configure VPS mode behind Cloudflare (HTTPS + Origin CA + AOP mTLS)
  --direct               Configure direct VPS mode (HTTPS without Cloudflare mTLS)
  --mode <mode>          Same as above: local | cloudflare | direct
  --domain <domain>      Domain name for cloudflare/direct mode (e.g. aria.example.com)
  -h, --help             Show this help message

Environment overrides:
  SETUP_MODE=local|cloudflare|direct
  DOMAIN=your.domain.com
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --local) CLI_MODE="local"; shift ;;
        --cloudflare) CLI_MODE="cloudflare"; shift ;;
        --direct) CLI_MODE="direct"; shift ;;
        --mode)
            [ $# -ge 2 ] || { echo "ERROR: --mode requires a value (local|cloudflare|direct)." >&2; exit 1; }
            CLI_MODE="$2"; shift 2 ;;
        --domain)
            [ $# -ge 2 ] || { echo "ERROR: --domain requires a hostname." >&2; exit 1; }
            CLI_DOMAIN="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "ERROR: Unknown option: $1" >&2; usage >&2; exit 1 ;;
    esac
done

ENV_MODE_OVERRIDE="${SETUP_MODE:-}"
ENV_DOMAIN_OVERRIDE="${DOMAIN:-}"
REQUESTED_MODE="${CLI_MODE:-$ENV_MODE_OVERRIDE}"
REQUESTED_DOMAIN="${CLI_DOMAIN:-$ENV_DOMAIN_OVERRIDE}"

if [ -n "$REQUESTED_MODE" ]; then
    case "$REQUESTED_MODE" in
        local|cloudflare|direct) ;;
        *) echo "ERROR: Invalid mode '$REQUESTED_MODE' (expected: local, cloudflare, or direct)." >&2; exit 1 ;;
    esac
fi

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

validate_domain() {
    local d="$1"
    if [[ ! "$d" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] || [[ "$d" == *".."* ]]; then
        echo "ERROR: Invalid domain '$d'. Use a bare hostname (no https:// or trailing slash)." >&2
        exit 1
    fi
}

generate_self_signed_cert() {
    local cert_domain="$1"
    local san="DNS:${cert_domain},DNS:*.${cert_domain}"
    if [ "$cert_domain" = "localhost" ]; then
        san="DNS:localhost,DNS:rclone.localhost,DNS:*.localhost,IP:127.0.0.1"
    fi
    echo "  → Generating self-signed SSL certificate for '${cert_domain}'..."
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout certs/aria2.key -out certs/aria2.pem \
        -subj "/CN=${cert_domain}" \
        -addext "subjectAltName=${san}" 2>/dev/null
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
ENV_EXISTED=0
if [ -f ".env" ]; then
    ENV_EXISTED=1
    EXISTING_DOMAIN=$(read_env_var DOMAIN)
    EXISTING_NGINX_CONF=$(read_env_var NGINX_CONF)
else
    EXISTING_DOMAIN=""
    EXISTING_NGINX_CONF=""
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

# Determine deployment mode without breaking existing production setups on re-run.
MODE=""
if [ -n "$REQUESTED_MODE" ]; then
    MODE="$REQUESTED_MODE"
elif [ "$EXISTING_NGINX_CONF" = "./aria2-nginx.local.conf" ] || [ "$EXISTING_NGINX_CONF" = "aria2-nginx.local.conf" ]; then
    MODE="local"
elif [ -n "$EXISTING_NGINX_CONF" ]; then
    MODE="existing"
elif [ "$ENV_EXISTED" -eq 1 ] && [ -n "$EXISTING_DOMAIN" ] && [ "$EXISTING_DOMAIN" != "localhost" ]; then
    MODE="existing"
elif [ -n "$REQUESTED_DOMAIN" ] && [ "$REQUESTED_DOMAIN" != "localhost" ]; then
    MODE="cloudflare"
elif [ -t 0 ]; then
    echo ""
    echo "Select deployment mode:"
    echo "  1) Local machine  — http://localhost (zero SSL / Cloudflare setup) [default]"
    echo "  2) VPS Cloudflare — HTTPS + Cloudflare Origin CA + AOP mTLS"
    echo "  3) VPS Direct     — HTTPS without Cloudflare mTLS"
    printf "Choice [1]: "
    read -r MODE_CHOICE || MODE_CHOICE="1"
    case "${MODE_CHOICE:-1}" in
        1|local) MODE="local" ;;
        2|cloudflare) MODE="cloudflare" ;;
        3|direct) MODE="direct" ;;
        *) echo "ERROR: Invalid choice '${MODE_CHOICE}'." >&2; exit 1 ;;
    esac
else
    MODE="local"
fi

# Resolve DOMAIN and NGINX_CONF for the chosen mode.
ACTIVE_NGINX_CONF="${EXISTING_NGINX_CONF:-./aria2-nginx.conf}"
DOMAIN="${REQUESTED_DOMAIN:-${EXISTING_DOMAIN:-localhost}}"

case "$MODE" in
    local)
        DOMAIN="localhost"
        if [ ! -f "aria2-nginx.local.conf" ]; then
            echo "ERROR: aria2-nginx.local.conf is missing." >&2
            exit 1
        fi
        ACTIVE_NGINX_CONF="./aria2-nginx.local.conf"
        set_env_var DOMAIN "$DOMAIN"
        set_env_var NGINX_CONF "$ACTIVE_NGINX_CONF"
        echo "  → Configured Local HTTP mode (DOMAIN=localhost, NGINX_CONF=${ACTIVE_NGINX_CONF})."
        ;;
    cloudflare|direct)
        if [ -z "$REQUESTED_DOMAIN" ] && { [ -z "$EXISTING_DOMAIN" ] || [ "$EXISTING_DOMAIN" = "localhost" ] || [ "$EXISTING_DOMAIN" = "nexly.dpdns.org" ]; }; then
            if [ -t 0 ]; then
                printf "Enter your domain (e.g. aria.example.com): "
                read -r DOMAIN
            else
                echo "ERROR: Mode '${MODE}' requires --domain <your.domain.com> (or DOMAIN=... env var)." >&2
                exit 1
            fi
        fi
        validate_domain "$DOMAIN"
        if [ ! -f "aria2-nginx.conf" ]; then
            echo "ERROR: aria2-nginx.conf template is missing." >&2
            exit 1
        fi
        awk -v d="$DOMAIN" '{ gsub(/nexly\.dpdns\.org/, d); print }' aria2-nginx.conf > aria2-nginx.active.conf
        if [ "$MODE" = "direct" ]; then
            awk '
                /^[[:space:]]*ssl_client_certificate[[:space:]]/ { print "    # " $0; next }
                /^[[:space:]]*ssl_verify_client[[:space:]]+on;/ { print "    # " $0; next }
                { print }
            ' aria2-nginx.active.conf > aria2-nginx.active.conf.tmp
            mv aria2-nginx.active.conf.tmp aria2-nginx.active.conf
        fi
        chmod 644 aria2-nginx.active.conf
        ACTIVE_NGINX_CONF="./aria2-nginx.active.conf"
        set_env_var DOMAIN "$DOMAIN"
        set_env_var NGINX_CONF "$ACTIVE_NGINX_CONF"
        echo "  → Configured ${MODE} mode for '${DOMAIN}' (NGINX_CONF=${ACTIVE_NGINX_CONF})."
        ;;
    existing)
        echo "  → Preserving existing Nginx configuration (${ACTIVE_NGINX_CONF}, DOMAIN=${DOMAIN})."
        ;;
esac

RPC_SECRET=$(read_env_var RPC_SECRET)
FB_USER=$(read_env_var FB_USER)
FB_PASS=$(read_env_var FB_PASS)
RCLONE_USER=$(read_env_var RCLONE_USER)
RCLONE_PASS=$(read_env_var RCLONE_PASS)

FB_USER="${FB_USER:-admin}"
RCLONE_USER="${RCLONE_USER:-admin}"

if [ -z "$RPC_SECRET" ] || [ -z "$RCLONE_PASS" ] || [ -z "$FB_PASS" ]; then
    echo "ERROR: RPC_SECRET, RCLONE_PASS, and FB_PASS must all be set in .env." >&2
    exit 1
fi
if [ "$RPC_SECRET" = "changeme" ] || [ "$RCLONE_PASS" = "changeme" ] || [ "$FB_PASS" = "changeme" ]; then
    echo "ERROR: Replace 'changeme' values in .env before running setup.sh." >&2
    echo "       Tip: delete .env and re-run ./setup.sh to auto-generate strong secrets." >&2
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
elif [ -f "aria2/aria2.conf" ]; then
    CONF_SECRET=$(grep -E '^rpc-secret=' aria2/aria2.conf | head -n 1 | cut -d '=' -f2- || true)
    if [ -n "$CONF_SECRET" ] && [ "$CONF_SECRET" != "$RPC_SECRET" ]; then
        echo "  ⚠️ Warning: RPC_SECRET in .env does not match rpc-secret in aria2/aria2.conf." >&2
        echo "     (This happens if .env was overwritten after setup.sh ran.)" >&2
        echo "     Update rpc-secret in aria2/aria2.conf or restore your original .env, then restart aria2-pro." >&2
    fi
fi

# Resolve active Nginx file path for conditional checks
ACTIVE_NGINX_FILE="${ACTIVE_NGINX_CONF#./}"

# Create .htpasswd only when HTTP Basic Auth is enabled in the active Nginx config
if [ ! -f ".htpasswd" ] && grep -Eq '^[[:space:]]*auth_basic_user_file' "$ACTIVE_NGINX_FILE" 2>/dev/null; then
    echo "  → Generating .htpasswd for user '${FB_USER}'..."
    if command -v htpasswd >/dev/null 2>&1; then
        htpasswd -cb .htpasswd "$FB_USER" "$FB_PASS"
    else
        PASS_HASH=$(openssl passwd -apr1 "$FB_PASS")
        echo "${FB_USER}:${PASS_HASH}" > .htpasswd
    fi
fi

# Generate self-signed SSL cert only when active Nginx config terminates TLS
if grep -Eq '^[[:space:]]*listen[[:space:]]+443[[:space:]]+ssl;' "$ACTIVE_NGINX_FILE" 2>/dev/null; then
    if [ ! -f "certs/aria2.key" ] || [ ! -f "certs/aria2.pem" ]; then
        generate_self_signed_cert "$DOMAIN"
    fi
fi

# Fetch Cloudflare Authenticated Origin Pulls CA only if enabled in active Nginx config
AOP_CA="certs/authenticated_origin_pull_ca.pem"
AOP_CA_URL="https://developers.cloudflare.com/ssl/static/authenticated_origin_pull_ca.pem"
if [ ! -f "$AOP_CA" ] && grep -Eq '^[[:space:]]*ssl_client_certificate[[:space:]]+/etc/nginx/certs/authenticated_origin_pull_ca\.pem;' "$ACTIVE_NGINX_FILE" 2>/dev/null; then
    echo "  → Fetching Cloudflare Authenticated Origin Pulls CA certificate..."
    AOP_TMP="${AOP_CA}.tmp"
    if command -v curl >/dev/null 2>&1 \
        && curl -fsSL --connect-timeout 10 --max-time 30 "$AOP_CA_URL" -o "$AOP_TMP" \
        && openssl x509 -in "$AOP_TMP" -noout >/dev/null 2>&1; then
        mv "$AOP_TMP" "$AOP_CA"
        chmod 644 "$AOP_CA"
    else
        rm -f "$AOP_TMP"
        echo "  ⚠️ Could not download $AOP_CA (required by ${ACTIVE_NGINX_FILE})." >&2
        echo "     Before starting nginx-proxy, either download it manually:" >&2
        echo "       curl -fsSL $AOP_CA_URL -o $AOP_CA" >&2
        echo "     or re-run ./setup.sh --direct --domain ${DOMAIN} (no Cloudflare mTLS)." >&2
    fi
fi

if [ -f "docker-compose.override.yml" ]; then
    echo "  ⚠️ Note: docker-compose.override.yml exists (local builds enabled)."
    echo "     Pass '-f docker-compose.yml' on production servers to pull Docker Hub images."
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
if [ "$(id -u)" -eq 0 ]; then
    chown -R "${TARGET_UID}:${TARGET_GID}" "${CHOWN_TARGETS[@]}" 2>/dev/null || true
elif command -v sudo >/dev/null 2>&1 && [ -t 0 ]; then
    sudo chown -R "${TARGET_UID}:${TARGET_GID}" "${CHOWN_TARGETS[@]}" 2>/dev/null || true
elif command -v sudo >/dev/null 2>&1; then
    sudo -n chown -R "${TARGET_UID}:${TARGET_GID}" "${CHOWN_TARGETS[@]}" 2>/dev/null || true
else
    chown -R "${TARGET_UID}:${TARGET_GID}" "${CHOWN_TARGETS[@]}" 2>/dev/null || true
fi

chmod 750 downloads aria2 rclone filebrowser-data
chmod 755 script
chmod 600 .env aria2/upload.log aria2/history.jsonl aria2/backup.log aria2/tracker.log aria2/upload-queue.json
[ -f "filebrowser-data/config.yaml" ] && chmod 600 filebrowser-data/config.yaml
[ -f "filebrowser-data/filebrowser.sqlite" ] && chmod 600 filebrowser-data/filebrowser.sqlite
[ -f ".htpasswd" ] && chmod 644 .htpasswd
[ -f "aria2-nginx.active.conf" ] && chmod 644 aria2-nginx.active.conf
chmod 644 cloud-destinations.json
[ -f "rclone/rclone.conf" ] && chmod 600 rclone/rclone.conf
[ -f "aria2/aria2.conf" ] && chmod 600 aria2/aria2.conf
[ -f "certs/aria2.key" ] && chmod 600 certs/aria2.key

echo "✅ [6/6] Pre-flight initialization complete!"
echo ""
echo "Next step — start the stack:"
echo "  docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d --remove-orphans"
echo ""
if [ "$MODE" = "local" ]; then
    cat <<EOF
Local URLs (once healthy):
  AriaNg (Downloader)   : http://localhost/
  Nexly Live Dashboard  : http://localhost/live/
  FileBrowser Quantum   : http://localhost/download/   (login: ${FB_USER} / FB_PASS in .env)
  Portainer (Docker UI) : http://localhost/portainer/  (note spelling: /portainer/)
  Rclone Web GUI        : http://rclone.localhost/     (/rclone/ redirects here; login: ${RCLONE_USER} / RCLONE_PASS in .env)
  Aria2 RPC Endpoint    : http://localhost/jsonrpc     (token: RPC_SECRET in .env)

Tips:
  - View generated passwords: grep -E '^(RPC_SECRET|RCLONE_USER|RCLONE_PASS|FB_USER|FB_PASS|DOMAIN)=' .env
  - Do NOT overwrite .env with 'cp .env.example .env' after setup.sh.
  - If rclone.localhost doesn't resolve, add '127.0.0.1 rclone.localhost' to /etc/hosts (or Windows hosts file).
  - Verify everything with: bash check.sh
EOF
elif [ "$MODE" = "cloudflare" ]; then
    cat <<EOF
Cloudflare VPS next steps:
  1. Save your wildcard Cloudflare Origin CA cert/key to certs/aria2.pem and certs/aria2.key (chmod 600 certs/aria2.key).
  2. Enable Authenticated Origin Pulls & Cloudflare Access for ${DOMAIN} and rclone.${DOMAIN} (Bypass /jsonrpc).
  3. Restart nginx-proxy after placing certs: docker compose -f docker-compose.yml restart nginx-proxy
  4. Verify everything with: bash check.sh
EOF
elif [ "$MODE" = "direct" ]; then
    cat <<EOF
Direct VPS next steps:
  1. Replace self-signed certs/aria2.pem and certs/aria2.key with valid TLS certs (e.g. Let's Encrypt).
  2. Enable HTTP Basic Auth (auth_basic / auth_basic_user_file) in ${ACTIVE_NGINX_FILE} or set DASHBOARD_USER/DASHBOARD_PASS in .env.
  3. Restart nginx-proxy after updating certs/config: docker compose -f docker-compose.yml restart nginx-proxy
  4. Verify everything with: bash check.sh
EOF
fi
