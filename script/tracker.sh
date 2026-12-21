#!/usr/bin/env bash
#
# https://github.com/P3TERX/aria2.conf
# File name: tracker.sh
# Description: Get BT trackers and add to Aria2
# Version: 3.2 (hardened escaping + jq RPC payload)
#

RED_FONT_PREFIX="\033[31m"
GREEN_FONT_PREFIX="\033[32m"
LIGHT_PURPLE_FONT_PREFIX="\033[1;35m"
FONT_COLOR_SUFFIX="\033[0m"
INFO="[${GREEN_FONT_PREFIX}INFO${FONT_COLOR_SUFFIX}]"
ERROR="[${RED_FONT_PREFIX}ERROR${FONT_COLOR_SUFFIX}]"
ARIA2_CONF="${1:-aria2.conf}"
DOWNLOADER="curl -fsSL --connect-timeout 5 --max-time 10 --retry 2"
NL=$'\n'

DATE_TIME() {
    date +"%m/%d %H:%M:%S"
}

FILTER_IPV6_IF_DISABLED() {
    local list="$1"
    if [ -f "$ARIA2_CONF" ] && grep -q '^disable-ipv6=true' "$ARIA2_CONF"; then
        printf '%s' "$list" | tr ',' '\n' | grep -v '\[.*\]' | paste -sd, -
    else
        printf '%s' "$list"
    fi
}

GET_TRACKERS() {
    if [[ -z "${CUSTOM_TRACKER_URL:-}" ]]; then
        echo && echo -e "$(DATE_TIME) ${INFO} Get BT trackers..."
        TRACKER=$(
            ${DOWNLOADER} https://trackerslist.com/all_aria2.txt ||
                ${DOWNLOADER} https://cdn.statically.io/gh/XIU2/TrackersListCollection/master/all_aria2.txt ||
                ${DOWNLOADER} https://trackers.p3terx.com/all_aria2.txt
        )
    else
        echo && echo -e "$(DATE_TIME) ${INFO} Get BT trackers from url(s): ${CUSTOM_TRACKER_URL} ..."
        TRACKER=""
        local URLS
        URLS=$(printf '%s' "${CUSTOM_TRACKER_URL}" | tr ',' "$NL")
        while IFS= read -r URL; do
            [ -z "$URL" ] && continue
            TRACKER+="$(${DOWNLOADER} "$URL" | tr ',' '\n')$NL"
        done <<< "$URLS"
        TRACKER="$(printf '%s' "$TRACKER" | awk 'NF' | sort -u | paste -sd, -)"
    fi

    TRACKER="$(FILTER_IPV6_IF_DISABLED "$TRACKER")"

    [[ -z "${TRACKER}" ]] && {
        echo
        echo -e "$(DATE_TIME) ${ERROR} Unable to get trackers, network failure or invalid links."
        exit 1
    }
}

ECHO_TRACKERS() {
    echo -e "
--------------------[BitTorrent Trackers]--------------------
${TRACKER}
--------------------[BitTorrent Trackers]--------------------
"
}

ADD_TRACKERS() {
    echo -e "$(DATE_TIME) ${INFO} Adding BT trackers to Aria2 configuration file ${LIGHT_PURPLE_FONT_PREFIX}${ARIA2_CONF}${FONT_COLOR_SUFFIX} ..." && echo
    if [ ! -f "${ARIA2_CONF}" ]; then
        echo -e "$(DATE_TIME) ${ERROR} '${ARIA2_CONF}' does not exist."
        exit 1
    fi

    if ! grep -q '^bt-tracker=' "${ARIA2_CONF}"; then
        printf '\nbt-tracker=\n' >> "${ARIA2_CONF}"
    fi

    local TMP_FILE
    TMP_FILE="$(mktemp)"
    awk -v trackers="bt-tracker=${TRACKER}" '
        /^bt-tracker=/ { if (!done) { print trackers; done=1 } next }
        { print }
    ' "${ARIA2_CONF}" > "$TMP_FILE"
    cat "$TMP_FILE" > "${ARIA2_CONF}"
    rm -f "$TMP_FILE"
    echo -e "$(DATE_TIME) ${INFO} BT trackers successfully added to Aria2 configuration file !"
}

ADD_TRACKERS_RPC() {
    local RPC_PAYLOAD
    if command -v jq >/dev/null 2>&1; then
        if [[ -n "${RPC_SECRET:-}" ]]; then
            RPC_PAYLOAD=$(jq -n --arg token "token:${RPC_SECRET}" --arg bt "${TRACKER}" \
                '{jsonrpc:"2.0",method:"aria2.changeGlobalOption",id:"tracker",params:[$token,{"bt-tracker":$bt}]}')
        else
            RPC_PAYLOAD=$(jq -n --arg bt "${TRACKER}" \
                '{jsonrpc:"2.0",method:"aria2.changeGlobalOption",id:"tracker",params:[{"bt-tracker":$bt}]}')
        fi
    else
        local ESC_SECRET ESC_TRACKER
        ESC_SECRET=$(printf '%s' "${RPC_SECRET:-}" | sed 's/\\/\\\\/g; s/"/\\"/g')
        ESC_TRACKER=$(printf '%s' "${TRACKER}" | sed 's/\\/\\\\/g; s/"/\\"/g')
        if [[ -n "${RPC_SECRET:-}" ]]; then
            RPC_PAYLOAD='{"jsonrpc":"2.0","method":"aria2.changeGlobalOption","id":"tracker","params":["token:'"${ESC_SECRET}"'",{"bt-tracker":"'"${ESC_TRACKER}"'"}]}'
        else
            RPC_PAYLOAD='{"jsonrpc":"2.0","method":"aria2.changeGlobalOption","id":"tracker","params":[{"bt-tracker":"'"${ESC_TRACKER}"'"}]}'
        fi
    fi
    curl "${RPC_ADDRESS}" -fsS -H "Content-Type: application/json" --data-binary "${RPC_PAYLOAD}" ||
        curl "https://${RPC_ADDRESS}" -kfsS -H "Content-Type: application/json" --data-binary "${RPC_PAYLOAD}"
}

ADD_TRACKERS_RPC_STATUS() {
    local RPC_RESULT
    RPC_RESULT=$(ADD_TRACKERS_RPC || true)
    if printf '%s' "${RPC_RESULT}" | grep -q '"OK"'; then
        echo -e "$(DATE_TIME) ${INFO} BT trackers successfully added to Aria2 !"
    else
        echo -e "$(DATE_TIME) ${ERROR} Network failure or Aria2 RPC interface error!"
    fi
}

ADD_TRACKERS_REMOTE_RPC() {
    echo -e "$(DATE_TIME) ${INFO} Adding BT trackers to remote Aria2: ${LIGHT_PURPLE_FONT_PREFIX}${RPC_ADDRESS%/*}${FONT_COLOR_SUFFIX} ..." && echo
    ADD_TRACKERS_RPC_STATUS
}

ADD_TRACKERS_LOCAL_RPC() {
    if [ ! -f "${ARIA2_CONF}" ]; then
        echo -e "$(DATE_TIME) ${ERROR} '${ARIA2_CONF}' does not exist."
        exit 1
    fi
    RPC_PORT=$(grep '^rpc-listen-port=' "${ARIA2_CONF}" | head -n 1 | cut -d= -f2-)
    RPC_SECRET=$(grep '^rpc-secret=' "${ARIA2_CONF}" | head -n 1 | cut -d= -f2-)
    [[ -n "${RPC_PORT}" ]] || {
        echo -e "$(DATE_TIME) ${ERROR} Aria2 configuration file incomplete."
        exit 1
    }
    RPC_ADDRESS="localhost:${RPC_PORT}/jsonrpc"
    echo -e "$(DATE_TIME) ${INFO} Adding BT trackers to Aria2 ..." && echo
    ADD_TRACKERS_RPC_STATUS
}

command -v curl >/dev/null 2>&1 || {
    echo -e "$(DATE_TIME) ${ERROR} curl is not installed."
    exit 1
}

if [ "${1:-}" = "cat" ]; then
    GET_TRACKERS
    ECHO_TRACKERS
elif [ "${1:-}" = "RPC" ]; then
    RPC_ADDRESS="${2}/jsonrpc"
    RPC_SECRET="${3:-}"
    GET_TRACKERS
    ECHO_TRACKERS
    ADD_TRACKERS_REMOTE_RPC
elif [ "${2:-}" = "RPC" ]; then
    GET_TRACKERS
    ECHO_TRACKERS
    ADD_TRACKERS
    echo
    ADD_TRACKERS_LOCAL_RPC
else
    GET_TRACKERS
    ECHO_TRACKERS
    ADD_TRACKERS
fi

exit 0
