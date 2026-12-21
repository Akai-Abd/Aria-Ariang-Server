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

echo "🔧 [1/6] Ensuring directory structure..."
mkdir -p certs downloads aria2 rclone script

echo "📁 [2/6] Fixing Docker bind-mount targets..."
# Docker creates missing host mount paths as directories if they don't exist.
if [ -d "filebrowser.db" ]; then
    echo "  ⚠️ Found filebrowser.db as directory (Docker mount artifact). Removing..."
    rm -rf "filebrowser.db"
fi
[ ! -f "filebrowser.db" ] && touch "filebrowser.db"

if [ -d "aria2/upload.log" ]; then
    echo "  ⚠️ Found aria2/upload.log as directory. Removing..."
    rm -rf "aria2/upload.log"
fi
[ ! -f "aria2/upload.log" ] && touch "aria2/upload.log"

if [ ! -s "cloud-destinations.json" ]; then
    echo '{"destinations":[]}' > "cloud-destinations.json"
fi

echo "🔐 [3/6] Configuring Environment & Credentials..."
if [ ! -f ".env" ]; then
    if [ -f ".env.example" ]; then
        echo "  → Copying .env.example to .env with generated strong secrets..."
        cp .env.example .env
        sed -i "s/^PUID=.*/PUID=$(id -u)/" .env
        sed -i "s/^PGID=.*/PGID=$(id -g)/" .env
        sed -i "s/^RPC_SECRET=.*/RPC_SECRET=$(gen_secret)/" .env
        sed -i "s/^RCLONE_PASS=.*/RCLONE_PASS=$(gen_secret)/" .env
        sed -i "s/^FB_PASS=.*/FB_PASS=$(gen_secret)/" .env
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

# Create .htpasswd if missing
if [ ! -f ".htpasswd" ]; then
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

if [ -f "docker-compose.override.yml" ]; then
    echo "  ⚠️ Note: docker-compose.override.yml exists (local builds enabled)."
    echo "     Remove or pass '-f docker-compose.yml' on production servers to pull Docker Hub images."
fi

echo "🗄️ [4/6] Initializing FileBrowser Database..."
if [ ! -s "filebrowser.db" ]; then
    echo "  → Initializing FileBrowser DB (min password length 10) & seeding admin user..."
    docker run --rm \
        -u "$(id -u):$(id -g)" \
        -v "$(pwd)/filebrowser.db:/database/filebrowser.db" \
        filebrowser/filebrowser config init -d /database/filebrowser.db

    docker run --rm \
        -u "$(id -u):$(id -g)" \
        -v "$(pwd)/filebrowser.db:/database/filebrowser.db" \
        filebrowser/filebrowser config set --minimumPasswordLength 10 -d /database/filebrowser.db

    docker run --rm \
        -u "$(id -u):$(id -g)" \
        -v "$(pwd)/filebrowser.db:/database/filebrowser.db" \
        filebrowser/filebrowser users add "$FB_USER" "$FB_PASS" --perm.admin -d /database/filebrowser.db
fi

echo "🛡️ [5/6] Setting least-privilege directory and file permissions..."
if command -v sudo >/dev/null 2>&1 && [ "$(id -u)" -ne 0 ]; then
    sudo chown -R "$(id -u):$(id -g)" downloads script aria2 rclone cloud-destinations.json filebrowser.db .htpasswd .env 2>/dev/null || true
else
    chown -R "$(id -u):$(id -g)" downloads script aria2 rclone cloud-destinations.json filebrowser.db .htpasswd .env 2>/dev/null || true
fi

chmod 750 downloads aria2 rclone
chmod 755 script
chmod 600 .env aria2/upload.log filebrowser.db
chmod 644 .htpasswd cloud-destinations.json
[ -f "rclone/rclone.conf" ] && chmod 600 rclone/rclone.conf
[ -f "aria2/aria2.conf" ] && chmod 600 aria2/aria2.conf
[ -f "certs/aria2.key" ] && chmod 600 certs/aria2.key
chmod 644 cloud-destinations.json

echo "✅ [6/6] Pre-flight initialization complete!"
echo "You can now run: docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d --remove-orphans"
