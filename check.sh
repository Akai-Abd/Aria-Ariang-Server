#!/usr/bin/env bash
# Advanced Config Check Script
# Fixed: Absolute paths for Oracle Cloud deployment

# Project directory (dynamic resolution)
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILED=0

# --- Colors & Styles ---
BOLD='\033[1m'
DIM='\033[2m'
RESET='\033[0m'

# Neon Palette
GREEN='\033[38;5;46m'
BLUE='\033[38;5;39m'
CYAN='\033[38;5;51m'
MAGENTA='\033[38;5;201m'
YELLOW='\033[38;5;226m'
RED='\033[38;5;196m'
ORANGE='\033[38;5;208m'
WHITE='\033[38;5;255m'
GRAY='\033[38;5;240m'

# Icons
ICON_TRACKER="📡"
ICON_DISK="💾"
ICON_DOCKER="🐳"
ICON_CLOUD="☁️"
ICON_ONEDRIVE="💎"
ICON_LOG="📜"
ICON_CHECK="✅"
ICON_X="❌"
ICON_WARN="⚠️"
ICON_SPEED="🚀"
ICON_FILE="📁"

# Load credentials and mode from .env without executing arbitrary shell code
RCLONE_USER=""
RCLONE_PASS=""
DOMAIN=""
NGINX_CONF=""
if [ -f "$PROJECT_DIR/.env" ]; then
    RCLONE_USER=$(grep -E '^RCLONE_USER=' "$PROJECT_DIR/.env" | head -n 1 | cut -d '=' -f2- | tr -d '"' || true)
    RCLONE_PASS=$(grep -E '^RCLONE_PASS=' "$PROJECT_DIR/.env" | head -n 1 | cut -d '=' -f2- | tr -d '"' || true)
    DOMAIN=$(grep -E '^DOMAIN=' "$PROJECT_DIR/.env" | head -n 1 | cut -d '=' -f2- | tr -d '"' || true)
    NGINX_CONF=$(grep -E '^NGINX_CONF=' "$PROJECT_DIR/.env" | head -n 1 | cut -d '=' -f2- | tr -d '"' || true)
fi

# Header (only clear on interactive terminal)
[ -t 1 ] && clear
echo -e "${BLUE}╔════════════════════════════════════════════════════════════════╗${RESET}"
echo -e "${BLUE}║          ${BOLD}${WHITE}SYSTEM HEALTH DASHBOARD${RESET}${BLUE}  |  ${CYAN}$(date '+%H:%M:%S %d-%b') ${BLUE}       ║${RESET}"
echo -e "${BLUE}╚════════════════════════════════════════════════════════════════╝${RESET}"

# --- 1. TRACKERS ---
echo -e "\n${MAGENTA}${ICON_TRACKER}  BITTORRENT TRACKERS${RESET}"
echo -e "${GRAY}──────────────────────────────────────────────────────────────────${RESET}"
if grep -q "^bt-tracker=" "$PROJECT_DIR/aria2/aria2.conf" 2>/dev/null; then
    COUNT=$(grep "bt-tracker=" "$PROJECT_DIR/aria2/aria2.conf" | awk -F= '{print $2}' | awk -F, '{print NF}')
    echo -e "   ${GREEN}${ICON_CHECK}  Status   :${RESET} ${BOLD}Active${RESET}"
    echo -e "   ${CYAN}ℹ️   Count    :${RESET} ${WHITE}${COUNT} Trackers Loaded${RESET}"
else
    echo -e "   ${RED}${ICON_X}  Status   : Missing Trackers${RESET}"
fi

# --- 2. DISK USAGE ---
echo -e "\n${YELLOW}${ICON_DISK}  DISK STORAGE${RESET}"
echo -e "${GRAY}──────────────────────────────────────────────────────────────────${RESET}"
# Parse POSIX df output for downloads storage (falls back to root; -P prevents line wrapping)
DISK_TARGET="$PROJECT_DIR/downloads"
[ -d "$DISK_TARGET" ] || DISK_TARGET="/"
DF_OUT=$(df -Ph "$DISK_TARGET" | tail -n 1)
SIZE=$(echo "$DF_OUT" | awk '{print $2}')
USED=$(echo "$DF_OUT" | awk '{print $3}')
AVAIL=$(echo "$DF_OUT" | awk '{print $4}')
PCT=$(echo "$DF_OUT" | awk '{print $5}')
echo -e "   ${BOLD}Storage ($DISK_TARGET) ${RESET}"
echo -e "   Used: ${RED}$USED${RESET} / ${GREEN}$SIZE${RESET}  (Free: ${BLUE}$AVAIL${RESET})"
# Draw bar
PERCENT=${PCT%\%}
[[ "$PERCENT" =~ ^[0-9]+$ ]] || PERCENT=0
BAR_LEN=40
FILLED=$((PERCENT * BAR_LEN / 100))
EMPTY=$((BAR_LEN - FILLED))
printf "   ["
for ((i = 0; i < FILLED; i++)); do printf "${GREEN}█${RESET}"; done
for ((i = 0; i < EMPTY; i++)); do printf "${GRAY}░${RESET}"; done
printf "] ${BOLD}%s${RESET}\n" "$PCT"

# --- 3. DOCKER SERVICES ---
echo -e "\n${BLUE}${ICON_DOCKER}  CONTAINER STATUS${RESET}"
echo -e "${GRAY}──────────────────────────────────────────────────────────────────${RESET}"
printf "   ${BOLD}%-16s %-30s %-10s${RESET}\n" "SERVICE" "STATUS" "UPTIME"
EXPECTED_CONTAINERS=(aria2-pro nginx-proxy rclone filebrowser portainer nexly-dashboard)
if DOCKER_OUT=$(docker ps -a --format "{{.Names}}|{{.Status}}" 2>&1); then
    for EXPECTED in "${EXPECTED_CONTAINERS[@]}"; do
        STATUS=$(printf '%s\n' "$DOCKER_OUT" | awk -F'|' -v name="$EXPECTED" '$1==name {print $2; exit}')
        if [ -z "$STATUS" ]; then
            STATE="${RED}● Missing${RESET}"
            UPTIME="-"
            FAILED=1
        elif [[ "$STATUS" == *"Up"* ]]; then
            STATE="${GREEN}● Online${RESET}"
            UPTIME=$(echo "$STATUS" | sed 's/Up //;s/ (.*)//')
        else
            STATE="${RED}● Offline${RESET}"
            UPTIME="-"
            FAILED=1
        fi
        printf "   %-16s %-40b %-10s\n" "$EXPECTED" "$STATE" "$UPTIME"
    done
else
    echo -e "   ${RED}${ICON_X}  Docker unreachable: ${DOCKER_OUT}${RESET}"
    FAILED=1
fi

# --- 4. CLOUD TRANSFER ---
echo -e "\n${CYAN}${ICON_CLOUD}  TRANSFER QUEUE${RESET}"
echo -e "${GRAY}──────────────────────────────────────────────────────────────────${RESET}"
if ! command -v jq >/dev/null 2>&1; then
    echo -e "   ${YELLOW}jq is not installed — skipping JSON stats${RESET}"
elif [ -z "$RCLONE_USER" ] || [ -z "$RCLONE_PASS" ]; then
    echo -e "   ${YELLOW}RCLONE_USER / RCLONE_PASS not set in .env${RESET}"
else
    STATS=$(docker exec -e RCLONE_RC_USER="$RCLONE_USER" -e RCLONE_RC_PASS="$RCLONE_PASS" \
        rclone rclone rc core/stats --rc-addr=http://127.0.0.1:5572 2>/dev/null || true)
    if [ -z "$STATS" ]; then
        echo -e "   ${RED}Unable to fetch stats (Rclone API unreachable)${RESET}"
        FAILED=1
    else
        TRANSFERS=$(echo "$STATS" | jq '.transferring | length')
        SPEED_BPS=$(echo "$STATS" | jq -r '.speed // 0')
        SPEED_MBPS=$(awk -v b="$SPEED_BPS" 'BEGIN { printf "%.2f", b / 1048576 }')
        LOCAL_FILES=$(find "$PROJECT_DIR/downloads" -mindepth 1 -maxdepth 1 -not -path '*/.*' 2>/dev/null | wc -l)

        echo -e "   ${ORANGE}${ICON_FILE}  Local Files  :${RESET} ${WHITE}$LOCAL_FILES items${RESET} (Waiting on SSD)"
        echo -e "   ${CYAN}${ICON_SPEED}  Upload Speed :${RESET} ${BOLD}${GREEN}$SPEED_MBPS MB/s${RESET}"

        if [ "$TRANSFERS" -gt 0 ]; then
            echo -e "   ${MAGENTA}🔄  Active Jobs  :${RESET} ${BOLD}$TRANSFERS uploading now${RESET}"
        else
            echo -e "   ${GRAY}💤  Active Jobs  : Idle${RESET}"
        fi
    fi
fi

# --- 5. CLOUD CAPACITY ---
echo -e "\n${WHITE}${ICON_ONEDRIVE}  CLOUD CAPACITY${RESET}"
echo -e "${GRAY}──────────────────────────────────────────────────────────────────${RESET}"
CLOUD_REMOTE=""
if command -v jq >/dev/null 2>&1 && [ -f "$PROJECT_DIR/cloud-destinations.json" ]; then
    CLOUD_REMOTE=$(jq -r '.destinations[]? | select(.enabled == true and (.remote // "") != "") | (.remote | sub(":$"; ""))' "$PROJECT_DIR/cloud-destinations.json" 2>/dev/null | head -n 1 || true)
fi
if [ -z "$CLOUD_REMOTE" ]; then
    echo -e "   ${GRAY}No enabled destination in cloud-destinations.json${RESET}"
elif ! command -v jq >/dev/null 2>&1; then
    echo -e "   ${YELLOW}jq is not installed — skipping capacity check${RESET}"
else
    ERR_LOG=$(mktemp)
    ABOUT=""
    for i in {1..3}; do
        ABOUT=$(docker exec rclone rclone about "${CLOUD_REMOTE}:" --config="/config/rclone/rclone.conf" --json 2>"$ERR_LOG" || true)
        if [ -n "$ABOUT" ]; then break; fi
        sleep 1
    done
    if [ -n "$ABOUT" ] && jq -e 'type == "object"' <<< "$ABOUT" >/dev/null 2>&1; then
        rm -f "$ERR_LOG"
        fmt_bytes='def fmt: if . == null then "Unknown" elif . >= 1099511627776 then ((. / 1099511627776 * 100 | round / 100) | tostring) + " TiB" else ((. / 1073741824 * 100 | round / 100) | tostring) + " GiB" end; fmt'
        O_TOTAL=$(echo "$ABOUT" | jq -r ".total | $fmt_bytes")
        O_USED=$(echo "$ABOUT" | jq -r ".used | $fmt_bytes")
        O_FREE=$(echo "$ABOUT" | jq -r ".free | $fmt_bytes")
        echo -e "   ${CYAN}${CLOUD_REMOTE}:${RESET}  ${GREEN}Total : $O_TOTAL${RESET}   |   ${RED}Used : $O_USED${RESET}   |   ${BLUE}Free : $O_FREE${RESET}"
    else
        echo -e "   ${RED}${ICON_WARN}  Connection Failed (${CLOUD_REMOTE}:)${RESET}"
        echo -e "   ${GRAY}Error Log: $(cat "$ERR_LOG")${RESET}"
        rm -f "$ERR_LOG"
        FAILED=1
    fi
fi

# --- 6. WEB ACCESS / NGINX ---
echo -e "\n${CYAN}🌐  WEB ACCESS & NGINX MODE${RESET}"
echo -e "${GRAY}──────────────────────────────────────────────────────────────────${RESET}"
ACTIVE_NGINX_REL="${NGINX_CONF:-./aria2-nginx.conf}"
ACTIVE_NGINX_FILE="$PROJECT_DIR/${ACTIVE_NGINX_REL#./}"
if [ ! -f "$ACTIVE_NGINX_FILE" ]; then
    echo -e "   ${RED}${ICON_X}  Missing Nginx config: ${ACTIVE_NGINX_REL}${RESET}"
    FAILED=1
else
    if grep -Eq '^[[:space:]]*ssl_verify_client[[:space:]]+on;' "$ACTIVE_NGINX_FILE"; then
        NGINX_MODE="HTTPS + Cloudflare AOP mTLS"
        IS_LOCAL_HTTP=0
    elif grep -Eq '^[[:space:]]*listen[[:space:]]+443[[:space:]]+ssl;' "$ACTIVE_NGINX_FILE"; then
        NGINX_MODE="HTTPS (Direct / No mTLS)"
        IS_LOCAL_HTTP=0
    else
        NGINX_MODE="Local HTTP"
        IS_LOCAL_HTTP=1
    fi
    echo -e "   ${CYAN}ℹ️   Config   :${RESET} ${WHITE}${ACTIVE_NGINX_REL}${RESET} (${NGINX_MODE})"
    echo -e "   ${CYAN}ℹ️   Domain   :${RESET} ${WHITE}${DOMAIN:-unset}${RESET}"

    if [ "${DOMAIN:-localhost}" = "localhost" ] && [ "$IS_LOCAL_HTTP" -eq 0 ]; then
        echo -e "   ${YELLOW}${ICON_WARN}  DOMAIN is localhost, but Nginx is in HTTPS/mTLS mode.${RESET}"
        echo -e "   ${GRAY}    Fix: ./setup.sh --local && docker compose -f docker-compose.yml up -d nginx-proxy${RESET}"
        FAILED=1
    elif [ "${DOMAIN:-localhost}" = "localhost" ] && grep -q 'nexly\.dpdns\.org' "$ACTIVE_NGINX_FILE"; then
        echo -e "   ${YELLOW}${ICON_WARN}  Nginx still references nexly.dpdns.org.${RESET}"
        echo -e "   ${GRAY}    Fix: ./setup.sh --local && docker compose -f docker-compose.yml up -d nginx-proxy${RESET}"
        FAILED=1
    elif [ "$IS_LOCAL_HTTP" -eq 1 ] && command -v curl >/dev/null 2>&1; then
        check_local_route() {
            local label="$1"
            local url="$2"
            local host_hdr="${3:-}"
            local code=""
            if [ -n "$host_hdr" ]; then
                code=$(curl -sS -o /dev/null -w "%{http_code}" --max-time 3 -H "Host: ${host_hdr}" "$url" 2>/dev/null || echo "000")
            else
                code=$(curl -sS -o /dev/null -w "%{http_code}" --max-time 3 "$url" 2>/dev/null || echo "000")
            fi
            local display_url="$url"
            [ -n "$host_hdr" ] && display_url="http://${host_hdr}/"
            if [[ "$code" =~ ^(200|301|302|401)$ ]]; then
                printf "   ${GREEN}${ICON_CHECK}${RESET}  %-16s %s ${GRAY}(HTTP %s)${RESET}\n" "$label" "$display_url" "$code"
            else
                printf "   ${RED}${ICON_X}${RESET}  %-16s %s ${RED}(HTTP %s)${RESET}\n" "$label" "$display_url" "$code"
                FAILED=1
            fi
        }
        check_local_route "AriaNg" "http://127.0.0.1/"
        check_local_route "Nexly Live" "http://127.0.0.1/live/"
        check_local_route "FileBrowser" "http://127.0.0.1/download/"
        check_local_route "Portainer" "http://127.0.0.1/portainer/"
        check_local_route "Rclone GUI" "http://127.0.0.1/" "rclone.localhost"
    fi
fi

# --- 7. LOGS ---
echo -e "\n${GRAY}${ICON_LOG}  RECENT ACTIVITY${RESET}"
echo -e "${GRAY}──────────────────────────────────────────────────────────────────${RESET}"
if [ -f "$PROJECT_DIR/aria2/upload.log" ]; then
    tail -n 3 "$PROJECT_DIR/aria2/upload.log" 2>/dev/null | while read -r line; do
        line=${line//\[SUCCESS\]/${GREEN}${ICON_CHECK} [SUCCESS]${RESET}}
        line=${line//\[INFO\]/${BLUE}ℹ️  [INFO]${RESET}}
        line=${line//\[ERROR\]/${RED}${ICON_X} [ERROR]${RESET}}
        line=${line//HANDED TO DASHBOARD/${MAGENTA}HANDOFF${RESET}}
        echo -e "$line"
    done
else
    echo -e "   ${GRAY}No recent activity${RESET}"
fi

echo -e "\n"
exit "$FAILED"
