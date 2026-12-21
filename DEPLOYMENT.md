# Deployment Guide

> **Goal:** Get **Aria-AriaNg Server** (`v1.3.0`) running smoothly from scratch on either your **local machine** or a **VPS** — without surprises.

---

## Table of Contents

- [Part A: Run on a Local Machine](#part-a-local)
- [Part B: Deploy on a VPS with Cloudflare (Recommended)](#part-b-vps-cloudflare)
- [Part C: Deploy on a VPS *Without* Cloudflare](#part-c-vps-direct)
- [Part D: Connect Cloud Storage (Optional — Rclone)](#part-d-rclone)
- [Part E: Common Problems & Instant Fixes](#part-e-troubleshooting)
- [Everyday Commands](#everyday-commands)
- [What's Running After Deployment](#running-services)

> [!IMPORTANT]
> The repository's [aria2-nginx.conf](aria2-nginx.conf) ships configured for the production domain (`nexly.dpdns.org`) and Cloudflare Authenticated Origin Pulls (mTLS). [setup.sh](setup.sh) automatically fetches `certs/authenticated_origin_pull_ca.pem` when missing so Nginx never crash-loops on a fresh clone, and each part below walks you through switching the domain and TLS mode cleanly.

---

<a id="part-a-local"></a>
## Part A: Run on a Local Machine

### Step 1 — Install prerequisites
- **Linux (Ubuntu/Debian):** install Docker, Git, and OpenSSL:
  ```bash
  sudo apt update && sudo apt install -y git curl openssl
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
  newgrp docker
  ```
- **Windows:** install **Docker Desktop** (enable WSL2 backend) + **Ubuntu** from Microsoft Store, then run all commands below inside the **Ubuntu (WSL2)** terminal.
- **macOS:** install **Docker Desktop** and make sure `git` and `openssl` are available. *(Replace `sed -i` with `sed -i ''` in Step 4 on macOS.)*

Make sure nothing else is using ports `80` or `443`.

### Step 2 — Download the project
```bash
git clone https://github.com/Akai-Abd/Aria-Ariang-Server.git
cd Aria-Ariang-Server
```

### Step 3 — Run first-time setup
```bash
chmod +x setup.sh check.sh
./setup.sh
```
This automatically:
- Creates folders (`downloads`, `aria2`, `rclone`, `script`, `certs`, `filebrowser-data`) and file bind-mounts (`aria2/upload.log`, `cloud-destinations.json`)
- Copies `.env.example` → `.env` with strong random passwords and matches your `PUID`/`PGID`
- Seeds `aria2/aria2.conf` and `filebrowser-data/config.yaml` (`minLength: 10`), and generates `.htpasswd` if Basic Auth is enabled in `aria2-nginx.conf`
- Creates a temporary self-signed HTTPS certificate (`certs/aria2.pem`, `certs/aria2.key`)
- Fetches `certs/authenticated_origin_pull_ca.pem` if missing and enabled in `aria2-nginx.conf`
- Sets least-privilege permissions (`750` on data/config dirs, `600` on secrets, keys, DB, and logs)

### Step 4 — Configure for `localhost`
Point the config at `localhost` and turn off Cloudflare-only client certificate verification:
```bash
sed -i 's/^DOMAIN=.*/DOMAIN=localhost/' .env
sed -i 's/nexly\.dpdns\.org/localhost/g' aria2-nginx.conf
sed -i 's/^\([[:space:]]*\)ssl_client_certificate/# \1ssl_client_certificate/' aria2-nginx.conf
sed -i 's/^\([[:space:]]*\)ssl_verify_client on;/# \1ssl_verify_client on;/' aria2-nginx.conf
```
*(Optional)* Edit `.env` (`nano .env`) to set your timezone, e.g. `TZ=UTC` or `TZ=America/New_York`.

### Step 5 — Save your generated passwords
```bash
grep -E '^(RPC_SECRET|RCLONE_USER|RCLONE_PASS|FB_USER|FB_PASS|DOMAIN)=' .env
```

### Step 6 — Start all services
```bash
docker compose -f docker-compose.yml pull
docker compose -f docker-compose.yml up -d --remove-orphans
```
Wait ~30 seconds, then verify:
```bash
docker compose -f docker-compose.yml ps
./check.sh
```
All 6 containers (`aria2-pro`, `nginx-proxy`, `rclone`, `filebrowser`, `portainer`, `nexly-dashboard`) should show **Up** (`healthy` where a healthcheck exists).

### Step 7 — Open the apps in your browser
Your browser will show a self-signed certificate warning the first time — click **Advanced → Proceed** once.

| App | URL | Login |
| :--- | :--- | :--- |
| **AriaNg** (Downloader) | `https://localhost/` | Paste `RPC_SECRET` inside Settings (see Step 8) |
| **Nexly Live Dashboard** | `https://localhost/live/` | No login locally |
| **FileBrowser Quantum** | `https://localhost/download/` | `FB_USER` / `FB_PASS` from `.env` |
| **Portainer** (Docker UI) | `https://localhost/portainer/` | Create your admin account on first visit |
| **Rclone Web GUI** | `https://rclone.localhost/` | `RCLONE_USER` / `RCLONE_PASS` from `.env` |

*(If `rclone.localhost` does not resolve on your computer, add `127.0.0.1 rclone.localhost` to `/etc/hosts` — or `C:\Windows\System32\drivers\etc\hosts` on Windows.)*

### Step 8 — Connect AriaNg to Aria2 (1-time)
1. Open `https://localhost/`.
2. Go to **AriaNg Settings → RPC**.
3. Set:
   - **Aria2 RPC Address:** `localhost`
   - **Protocol:** `HTTPS`
   - **Port:** `443`
   - **RPC Path:** `jsonrpc`
   - **Aria2 RPC Secret Token:** paste `RPC_SECRET` from `.env`
4. Reload the page — Aria2 Status should turn **Connected**.

---

<a id="part-b-vps-cloudflare"></a>
## Part B: Deploy on a VPS with Cloudflare (Recommended)

### What you need before starting
- A fresh **Ubuntu/Debian VPS** (1 GB RAM minimum, **2 GB+ recommended**; e.g. Oracle Cloud Always Free ARM, Hetzner, DigitalOcean)
- A **domain name** added to Cloudflare (free plan is enough)
- SSH access to your VPS

### Step 1 — Set up Cloudflare DNS & SSL mode
1. In Cloudflare **DNS → Records**, add two **A records** pointing to your VPS public IP, both with **Proxy status = Proxied (orange cloud)**:
   - `yourdomain.com` → `YOUR_VPS_IP`
   - `rclone.yourdomain.com` → `YOUR_VPS_IP`
2. Go to **SSL/TLS → Overview** and set encryption mode to **Full (strict)**.

### Step 2 — Open firewall ports on your VPS provider
- **Most VPS providers:** allow inbound **TCP `22`**, **TCP `80`**, and **TCP `443`**.
- **Oracle Cloud (important extra step):** go to **Networking → Virtual Cloud Networks → your VCN → Default Security List → Add Ingress Rules** and add TCP `80` and TCP `443` from `0.0.0.0/0` (or Cloudflare IP ranges). Add TCP/UDP `6888` only if you enable inbound BitTorrent/DHT in [docker-compose.yml](docker-compose.yml).

### Step 3 — Run the automated installer on your VPS
SSH into your server and run [deploy.sh](deploy.sh):
```bash
curl -fsSL https://raw.githubusercontent.com/Akai-Abd/Aria-Ariang-Server/main/deploy.sh | bash
cd ~/Aria-Ariang-Server
```
This installs system packages (`git`, `curl`, `jq`, `apache2-utils`, `iptables-persistent`), opens OS firewall ports `80`/`443`, installs Docker, clones the repo, runs [setup.sh](setup.sh) (including fetching `certs/authenticated_origin_pull_ca.pem`), pulls Docker Hub images, and starts the stack.

> [!NOTE]
> If you prefer manual setup instead of `deploy.sh`, install Docker (`curl -fsSL https://get.docker.com | sudo sh && sudo usermod -aG docker "$USER" && newgrp docker`), clone the repo, and run `./setup.sh`.

### Step 4 — Set your real domain (and timezone)
Replace `yourdomain.com` with your actual domain (no `https://`, no trailing slash):
```bash
sed -i 's/^DOMAIN=.*/DOMAIN=yourdomain.com/' .env
sed -i 's/nexly\.dpdns\.org/yourdomain.com/g' aria2-nginx.conf
```
*(This updates both plain and URL-encoded `rclone.yourdomain.com` redirects in [aria2-nginx.conf](aria2-nginx.conf).)*

Optional — update timezone (or Rclone tuning / `BACKUP_DEST`) in `.env`:
```bash
nano .env
```

> [!WARNING]
> `setup.sh` rejects empty or `changeme` values for `RPC_SECRET`, `RCLONE_PASS`, and `FB_PASS`.

Save your generated credentials:
```bash
grep -E '^(RPC_SECRET|RCLONE_USER|RCLONE_PASS|FB_USER|FB_PASS|DOMAIN)=' .env
```

### Step 5 — Install Cloudflare Origin CA + enable Authenticated Origin Pulls
1. In Cloudflare, go to **SSL/TLS → Origin Server → Create Certificate**:
   - Keep **Generate private key and CSR with Cloudflare**
   - Hostnames: `yourdomain.com`, `*.yourdomain.com`
   - Validity: 15 years (default)
   - Click **Create**.
2. Save the **Origin Certificate** to `certs/aria2.pem`:
   ```bash
   nano certs/aria2.pem
   ```
3. Save the **Private Key** to `certs/aria2.key` and lock permissions:
   ```bash
   nano certs/aria2.key
   chmod 600 certs/aria2.key
   ```
4. Verify `certs/authenticated_origin_pull_ca.pem` was fetched by `setup.sh` (download manually if your server was offline):
   ```bash
   ls -l certs/authenticated_origin_pull_ca.pem || \
     curl -fsSL https://developers.cloudflare.com/ssl/static/authenticated_origin_pull_ca.pem -o certs/authenticated_origin_pull_ca.pem
   ```
5. In Cloudflare **SSL/TLS → Origin Server**, toggle **Authenticated Origin Pulls** to **ON**.

### Step 6 — Protect your server with Cloudflare Zero Trust Access
1. Open **Cloudflare Zero Trust → Access → Applications → Add an application → Self-hosted**.
2. **Application 1 (Main login protection):**
   - Add domain `yourdomain.com` (leave path empty)
   - Add domain `rclone.yourdomain.com` (leave path empty)
   - Policy: **Allow** → Emails → enter your own email address.
3. **Application 2 (Allow Aria2 RPC with its token):**
   - Domain: `yourdomain.com`, Path: `jsonrpc`
   - Policy: **Bypass** → Everyone. *(Aria2 still enforces `RPC_SECRET`.)*

### Step 7 — Restart Nginx & verify everything
```bash
docker compose -f docker-compose.yml up -d --remove-orphans
docker compose -f docker-compose.yml restart nginx-proxy
docker compose -f docker-compose.yml ps
./check.sh
```

> [!IMPORTANT]
> Always pass `-f docker-compose.yml` on production servers if a local `docker-compose.override.yml` exists; otherwise Compose attempts local image builds instead of pulling pre-built Docker Hub images.

#### Service URLs

| Service | URL | Authentication |
| :--- | :--- | :--- |
| **AriaNg** | `https://yourdomain.com/` | Cloudflare Access + `RPC_SECRET` in Settings → RPC |
| **Aria2 RPC** | `https://yourdomain.com/jsonrpc` | Access Bypass + `RPC_SECRET` |
| **Nexly Live Dashboard** | `https://yourdomain.com/live/` | Cloudflare Access |
| **FileBrowser Quantum** | `https://yourdomain.com/download/` | Cloudflare Access + `FB_USER` / `FB_PASS` |
| **Portainer** | `https://yourdomain.com/portainer/` | Cloudflare Access + initial admin setup |
| **Rclone Web GUI** | `https://rclone.yourdomain.com/` (`/rclone/` redirects here) | Cloudflare Access + `RCLONE_USER` / `RCLONE_PASS` |

---

<a id="part-c-vps-direct"></a>
## Part C: Deploy on a VPS *Without* Cloudflare

If you want to connect directly to your domain (no Cloudflare proxy):

1. Run **Steps 2–4** from Part B (skip Step 1).
2. In [aria2-nginx.conf](aria2-nginx.conf), disable Cloudflare mTLS:
   ```bash
   sed -i 's/^\([[:space:]]*\)ssl_client_certificate/# \1ssl_client_certificate/' aria2-nginx.conf
   sed -i 's/^\([[:space:]]*\)ssl_verify_client on;/# \1ssl_verify_client on;/' aria2-nginx.conf
   ```
3. **Turn on HTTP Basic Auth** so your server is password-protected (required on a public IP):
   - Edit `aria2-nginx.conf` (`nano aria2-nginx.conf`).
   - Inside **both** `listen 443 ssl;` `server { ... }` blocks, add:
     ```nginx
     auth_basic "Restricted";
     auth_basic_user_file /etc/nginx/.htpasswd;
     ```
   - Inside `location ^~ /jsonrpc {` **and** `location ^~ /rclone-api/ {`, add:
     ```nginx
     auth_basic off;
     ```
     *(So Aria2 uses `RPC_SECRET` and Rclone API uses `RCLONE_USER`/`RCLONE_PASS` instead of colliding with `.htpasswd`.)*
   - Uncomment `- ./.htpasswd:/etc/nginx/.htpasswd:ro` under `nginx-proxy.volumes` in [docker-compose.yml](docker-compose.yml), then re-run `./setup.sh` to generate `.htpasswd` with `FB_USER` / `FB_PASS` from `.env`.
   - *(Optional)* Also set `DASHBOARD_USER` / `DASHBOARD_PASS` in `.env` for app-level auth on Nexly Live.
4. Replace the self-signed `certs/aria2.pem` and `certs/aria2.key` with valid **Let's Encrypt** certificates (or mount Certbot's certs and add a `certbot` service with a reload hook).
5. Start/restart and verify:
   ```bash
   docker compose -f docker-compose.yml up -d --remove-orphans
   docker compose -f docker-compose.yml restart nginx-proxy
   ./check.sh
   ```

---

<a id="part-d-rclone"></a>
## Part D: Connect Cloud Storage (Optional — Rclone)

Cloud providers (Google Drive, OneDrive, etc.) need a browser to log in, so authorize on your **local machine** first:

```bash
# 1. On your local machine (with browser access):
rclone config

# 2. Either paste the block from ~/.config/rclone/rclone.conf into:
#    Nexly Live (/live/) → Cloud drawer → rclone.conf tab
#    OR copy directly via scp:
scp ~/.config/rclone/rclone.conf user@YOUR_VPS_IP:~/Aria-Ariang-Server/rclone/
ssh user@YOUR_VPS_IP "chmod 600 ~/Aria-Ariang-Server/rclone/rclone.conf && cd ~/Aria-Ariang-Server && docker compose -f docker-compose.yml restart rclone dashboard"
```

Then add and enable destinations in the **Nexly Live Cloud drawer** (or edit `cloud-destinations.json`). Completed downloads are uploaded automatically and deleted locally **only** after every enabled destination succeeds.

---

<a id="part-e-troubleshooting"></a>
## Part E: Common Problems & Instant Fixes

| Problem | Cause | Fix |
| :--- | :--- | :--- |
| **`nginx-proxy` keeps restarting** | Missing `authenticated_origin_pull_ca.pem` or bad cert path | Check `docker compose -f docker-compose.yml logs nginx-proxy`. Download the CA cert (Part B Step 5) or comment out `ssl_client_certificate` + `ssl_verify_client on;`. |
| **HTTP 400 ("No required SSL certificate was sent")** | Direct-to-origin request while Cloudflare mTLS is ON | Always visit via your Cloudflare-proxied domain and ensure **Authenticated Origin Pulls** is ON in Cloudflare SSL/TLS → Origin Server. |
| **Cloudflare 522 / 526** | Firewall blocked or wrong SSL mode | Open ports `80`/`443` (plus Oracle VCN Security List), check DNS A records, set SSL mode to **Full (strict)**, and verify `certs/aria2.pem` + `certs/aria2.key` match your domain. |
| **Aria2 `errorCode=16: Permission denied`** | `downloads/` owned by root instead of `${PUID}:${PGID}` | Re-run `./setup.sh` inside the project folder to repair ownership and permissions. |
| **FileBrowser won't start or rejects login** | Missing or unreadable `filebrowser-data/config.yaml` | Run `docker compose -f docker-compose.yml stop filebrowser && ./setup.sh && docker compose -f docker-compose.yml up -d filebrowser`. |
| **Rclone Web GUI missing under `/rclone/`** | `rclone/rclone:1.76.1` (`rclone gui`) requires root `/` path | Access via `https://rclone.yourdomain.com/` (or `https://rclone.localhost/` locally). `/rclone/` redirects there automatically. |
| **Port 80/443 already in use (local)** | Another app (Apache/Nginx/IIS/Caddy) holds the ports | Stop the other web server and re-run `docker compose -f docker-compose.yml up -d`. |
| **Docker tries to build instead of pulling** | A local `docker-compose.override.yml` exists | Always pass `-f docker-compose.yml` to `docker compose` commands. |
| **BitTorrent downloads stay at 0 peers** | Inbound BT/DHT port `6888` is commented out | Uncomment ports `6888:6888/tcp` and `6888:6888/udp` in [docker-compose.yml](docker-compose.yml) and open TCP/UDP `6888` in your firewall/VCN. |

---

<a id="everyday-commands"></a>
## Everyday Commands

```bash
# Check health dashboard
./check.sh

# Check container status
docker compose -f docker-compose.yml ps

# View logs for one service (e.g., nginx-proxy, aria2-pro, rclone, dashboard, filebrowser)
docker compose -f docker-compose.yml logs -f --tail=50 nginx-proxy

# Restart everything
docker compose -f docker-compose.yml restart

# Update to latest images
docker compose -f docker-compose.yml pull && docker compose -f docker-compose.yml up -d --remove-orphans

# Stop everything
docker compose -f docker-compose.yml down
```

---

<a id="running-services"></a>
## What's Running After Deployment

| Container | Purpose | Internal Port | Memory Limit |
| :--- | :--- | :---: | :---: |
| **aria2-pro** | Download engine + `crond` (trackers & backups) | `6800` | `512m` |
| **nginx-proxy** | Reverse proxy, TLS 1.2/1.3, AOP mTLS, AriaNg | `80`, `443` | `128m` |
| **rclone** | Cloud sync engine & `rclone gui` (`1.76.1`) | `5580`, `5572` | `640m` |
| **filebrowser** | FileBrowser Quantum web file manager (`PUID:PGID`) | `80` | `128m` |
| **portainer** | Docker management UI (distroless) | `9000` | `192m` |
| **nexly-dashboard** | Precision Obsidian monitoring UI (`PUID:PGID`) | `3000` | `256m` |

---

> For day-to-day management commands, see [MAINTENANCE_CHEAT_SHEET.md](MAINTENANCE_CHEAT_SHEET.md).
