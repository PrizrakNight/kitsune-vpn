#!/usr/bin/env bash
# Kitsune client management. All output is a single JSON line (see PROTOCOL.md).
#
#   kitsune-clients.sh probe                  is this server set up in a way Kitsune can manage?
#   kitsune-clients.sh list                   server info and every client with its configs
#   kitsune-clients.sh add <name> [expires]   create a client; expires is a Unix time, 0 = never
#   kitsune-clients.sh revoke <id>            delete a client and cut its access
#   kitsune-clients.sh sync                   apply the registry to Xray and Hysteria2 (run by a timer)
#
# The registry (/etc/kitsune/clients.json) is the source of truth for clients. Expired clients
# stay in the registry so the app can show them, but lose access on the next sync.
set -uo pipefail
export LC_ALL=C.UTF-8

CMD="${1:-list}"
STATE_DIR=/etc/kitsune
STATE="$STATE_DIR/state.env"
LEGACY_STATE=/etc/protectedvpn/state.env
SERVER_ENV="$STATE_DIR/server.env"
REGISTRY="$STATE_DIR/clients.json"
INSTALL_PATH=/usr/local/lib/kitsune/kitsune-clients.sh
XRAY_BIN=/usr/local/bin/xray
XRAY_CFG=/usr/local/etc/xray/config.json
XRAY_TAG='vless-xhttp-reality'
HY_CFG=/etc/hysteria/config.yaml
WEBROOT=/var/www/kitsune
NGINX_LOCAL_PORT=8443

# ---------------------------------------------------------------- JSON output
out_fail() { jq -cn --arg c "$1" --arg e "$2" '{ok:false,code:$c,error:$e}'; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

[[ $EUID -eq 0 ]] || { echo '{"ok":false,"code":"not_root","error":"Root privileges are required"}'; exit 1; }
have jq || { echo '{"ok":false,"code":"no_jq","error":"jq is not installed"}'; exit 1; }

now() { date +%s; }
uri() { jq -rn --arg s "$1" '$s|@uri'; }
service_group() {
  local g u
  g="$(systemctl show -p Group --value "$1" 2>/dev/null)"; [[ -n "$g" ]] && { echo "$g"; return; }
  u="$(systemctl show -p User --value "$1" 2>/dev/null)"; id -gn "${u:-root}" 2>/dev/null || echo root
}

# ---------------------------------------------------------------- state
# shellcheck disable=SC1090
load_state() {
  [[ -f "$STATE" ]] && source "$STATE"
  [[ ! -f "$STATE" && -f "$LEGACY_STATE" ]] && source "$LEGACY_STATE"
  return 0
}

# compatible: an Xray VLESS + XHTTP + REALITY inbound set up by Kitsune and its saved keys.
compatible() {
  [[ -x "$XRAY_BIN" && -f "$XRAY_CFG" ]] || { echo no_xray; return 1; }
  jq -e --arg t "$XRAY_TAG" '.inbounds[]? | select(.tag == $t and .streamSettings.security == "reality")' "$XRAY_CFG" >/dev/null 2>&1 \
    || { echo no_kitsune_inbound; return 1; }
  [[ -f "$STATE" || -f "$LEGACY_STATE" ]] || { echo no_state; return 1; }
  load_state
  [[ -n "${PUBLIC_KEY:-}" ]] || { echo no_keys; return 1; }
  return 0
}

# Rebuilds server.env from the live configs for servers set up before it existed.
adopt_server_env() {
  [[ -f "$SERVER_ENV" ]] && return 0
  load_state
  local inbound target hy=0 hy_port=443 obfs=0 obfs_pass="" adblock=0 domain=""
  inbound="$(jq -c --arg t "$XRAY_TAG" '.inbounds[] | select(.tag == $t)' "$XRAY_CFG")"
  target="$(jq -r '.streamSettings.realitySettings.target // .streamSettings.realitySettings.dest // ""' <<<"$inbound")"
  [[ "$target" == "127.0.0.1:$NGINX_LOCAL_PORT" ]] && domain="$(jq -r '.streamSettings.realitySettings.serverNames[0]' <<<"$inbound")"
  jq -e '.routing.rules[]? | select(.outboundTag == "block" and ((.domain // []) | index("geosite:category-ads-all")))' "$XRAY_CFG" >/dev/null 2>&1 && adblock=1
  if [[ -f "$HY_CFG" ]] && systemctl is-enabled --quiet hysteria-server 2>/dev/null; then
    hy=1
    hy_port="$(awk -F: '/^listen:/{gsub(/ /,"",$NF); print $NF; exit}' "$HY_CFG")"
    grep -q '^obfs:' "$HY_CFG" && { obfs=1; obfs_pass="$(awk '/^    password:/{print $2; exit}' "$HY_CFG")"; }
  fi
  write_server_env \
    SERVER_IP="${SERVER_IP:-}" DOMAIN="$domain" \
    SNI="$(jq -r '.streamSettings.realitySettings.serverNames[0]' <<<"$inbound")" \
    XRAY_PORT="$(jq -r '.port' <<<"$inbound")" PUBLIC_KEY="$PUBLIC_KEY" \
    SHORT_ID="$(jq -r '.streamSettings.realitySettings.shortIds[0]' <<<"$inbound")" \
    XHTTP_PATH="$(jq -r '.streamSettings.xhttpSettings.path' <<<"$inbound")" \
    ENABLE_HY="$hy" HY_PORT="${hy_port:-443}" HY_SNI="${HY_SNI:-}" HY_INSECURE="${HY_INSECURE:-1}" HY_PIN="${HY_PIN:-}" \
    HY_OBFS="$obfs" HY_OBFS_PASS="$obfs_pass" ADBLOCK="$adblock" SUB_TOKEN="${SUB_TOKEN:-}"
}

# write_server_env KEY=value ...
write_server_env() {
  local kv
  for kv in "$@"; do printf '%s=%q\n' "${kv%%=*}" "${kv#*=}"; done | (umask 077; cat >"$SERVER_ENV.tmp")
  mv "$SERVER_ENV.tmp" "$SERVER_ENV"
}

# Rebuilds the registry from the live configs for servers set up before it existed.
adopt_registry() {
  [[ -f "$REGISTRY" ]] && return 0
  load_state
  local hy_users="{}" line
  if [[ -f "$HY_CFG" ]]; then
    while IFS= read -r line; do
      hy_users="$(jq -c --arg k "${line%%:*}" --arg v "${line#*: }" '. + {($k): $v}' <<<"$hy_users")"
    done < <(awk '/^  userpass:/{u=1; next} u && /^    /{sub(/^    /,""); print; next} u{exit}' "$HY_CFG")
  fi
  local created; created="$(stat -c %Y "$XRAY_CFG")"
  jq --arg t "$XRAY_TAG" --argjson hy "$hy_users" --argjson created "$created" '
    [.inbounds[] | select(.tag == $t) | .settings.clients[]
      | { id: (.email // .id[0:8]), name: (.email // .id[0:8]), uuid: .id,
          hy_pass: ($hy[.email // ""] // ""), created: $created, expires: 0 }]
    | {version: 1, clients: .}' "$XRAY_CFG" | write_registry
}

write_registry() { (umask 077; cat >"$REGISTRY.tmp") && jq -e . "$REGISTRY.tmp" >/dev/null && mv "$REGISTRY.tmp" "$REGISTRY"; }

# shellcheck disable=SC1090
load_server() {
  compatible >/dev/null || out_fail not_compatible "This server was not set up by Kitsune."
  mkdir -p "$STATE_DIR"; chmod 700 "$STATE_DIR"
  adopt_server_env; adopt_registry
  source "$SERVER_ENV"
}

# Clients that currently have access.
active_clients() { jq -c --argjson now "$(now)" '[.clients[] | select(.expires == 0 or .expires > $now)]' "$REGISTRY"; }

# ---------------------------------------------------------------- client configs
# client_json <client object>: the client with its links and Xray client configs.
client_json() {
  local c="$1" id name uuid hy_pass vless hy="" sub=""
  id="$(jq -r .id <<<"$c")"; name="$(jq -r .name <<<"$c")"; uuid="$(jq -r .uuid <<<"$c")"; hy_pass="$(jq -r .hy_pass <<<"$c")"
  vless="vless://${uuid}@${SERVER_IP}:${XRAY_PORT}?encryption=none&security=reality&sni=$(uri "$SNI")&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=xhttp&path=$(uri "$XHTTP_PATH")&mode=auto#$(uri "Kitsune | $name")"
  if [[ "$ENABLE_HY" == 1 && -n "$hy_pass" ]]; then
    hy="hysteria2://$(uri "$id"):${hy_pass}@${SERVER_IP}:${HY_PORT}/?sni=$(uri "$HY_SNI")&insecure=${HY_INSECURE}"
    [[ -n "${HY_PIN:-}" ]] && hy+="&pinSHA256=${HY_PIN}"
    [[ "$HY_OBFS" == 1 ]] && hy+="&obfs=salamander&obfs-password=${HY_OBFS_PASS}"
    hy+="#$(uri "Kitsune backup | $name")"
  fi
  [[ -n "$DOMAIN" && -n "${SUB_TOKEN:-}" ]] && sub="https://$DOMAIN/s/$SUB_TOKEN/$id"
  jq -c --argjson now "$(now)" --arg v "$vless" --arg h "$hy" --arg s "$sub" \
    --argjson sj "$(xray_client_config "$uuid" "$name" smart)" --argjson fj "$(xray_client_config "$uuid" "$name" full)" \
    '{id, name, created, expires, active: (.expires == 0 or .expires > $now),
      vless: $v, hysteria2: $h, subscription_url: $s, smart_json: $sj, full_json: $fj}' <<<"$c"
}

# Whether the installed Xray reads outbound servers directly from "settings" (25.9.10 and newer).
# Newer releases accept nothing else since 26.12.22, older ones only the nested "vnext".
xray_reads_flat() {
  local v; v="$("${XRAY_BIN:-/usr/local/bin/xray}" version 2>/dev/null | awk 'NR==1{print $2}')"
  [[ -z "$v" || "$(printf '%s\n' "$v" 25.9.10 | sort -V | head -n1)" == 25.9.10 ]]
}

# Full Xray client config. Phone DNS queries are captured (dns-out) and resolved over DoH inside
# the tunnel, so the ISP can neither see nor spoof them.
# smart: Russian sites go direct (banks, public services); full: everything through the VPN.
xray_client_config() {
  local uuid="$1" name="$2" mode="$3"
  jq -cn --arg remarks "Kitsune $mode | $name" --arg mode "$mode" --argjson nested "$(xray_reads_flat && echo false || echo true)" \
    --argjson adblock "$([[ "$ADBLOCK" == 1 ]] && echo true || echo false)" \
    --arg ip "$SERVER_IP" --argjson port "$XRAY_PORT" --arg id "$uuid" --arg sni "$SNI" \
    --arg pbk "$PUBLIC_KEY" --arg sid "$SHORT_ID" --arg path "$XHTTP_PATH" '
  def ru_domains: ["domain:ru", "domain:su", "domain:xn--p1ai", "domain:xn--d1acj3b", "domain:yandex.net", "domain:vk.com", "domain:userapi.com"];
  {
    remarks: $remarks,
    log: { loglevel: "warning" },
    dns: {
      servers: (
        [ { address: "https://1.1.1.1/dns-query", skipFallback: false },
          { address: "https://8.8.8.8/dns-query", skipFallback: false } ]
        + (if $mode == "smart" then [ { address: "77.88.8.8", port: 53, domains: ru_domains, skipFallback: true } ] else [] end)
      ),
      queryStrategy: "UseIPv4"
    },
    inbounds: [
      { tag: "socks", listen: "127.0.0.1", port: 10808, protocol: "socks",
        settings: { auth: "noauth", udp: true },
        sniffing: { enabled: true, destOverride: ["http","tls","quic"], routeOnly: false } },
      { tag: "http", listen: "127.0.0.1", port: 10809, protocol: "http", settings: {} }
    ],
    outbounds: [
      { tag: "proxy", protocol: "vless",
        settings: (if $nested then { vnext: [ { address: $ip, port: $port, users: [ { id: $id, encryption: "none" } ] } ] }
          else { address: $ip, port: $port, id: $id, encryption: "none" } end),
        streamSettings: { network: "xhttp", xhttpSettings: { path: $path, mode: "auto" },
          security: "reality",
          realitySettings: { serverName: $sni, fingerprint: "chrome", publicKey: $pbk, password: $pbk, shortId: $sid, spiderX: "/" } } },
      { tag: "direct", protocol: "freedom", streamSettings: { sockopt: { domainStrategy: "UseIPv4" } } },
      { tag: "block", protocol: "blackhole" },
      { tag: "dns-out", protocol: "dns" }
    ],
    routing: {
      domainStrategy: "IPIfNonMatch",
      rules: (
        [ { type: "field", inboundTag: ["socks","http"], port: "53", outboundTag: "dns-out" },
          { type: "field", ip: ["1.1.1.1","8.8.8.8"], outboundTag: "proxy" } ]
        + (if $adblock then [ { type: "field", domain: ["geosite:category-ads-all"], outboundTag: "block" } ] else [] end)
        + [ { type: "field", ip: ["geoip:private"], outboundTag: "direct" } ]
        + (if $mode == "smart" then
            [ { type: "field", ip: ["77.88.8.8"], outboundTag: "direct" },
              { type: "field", domain: ru_domains, outboundTag: "direct" },
              { type: "field", ip: ["geoip:ru"], outboundTag: "direct" } ]
          else [] end)
        + [ { type: "field", network: "tcp,udp", outboundTag: "proxy" } ]
      )
    }
  }'
}

# ---------------------------------------------------------------- applying the registry
# Brings Xray, Hysteria2 and subscriptions in line with the active clients.
# Services are restarted only when their client list actually changed. With DEFER_RESTART=1
# the restart happens a few seconds later: the phone sending the command may be connected
# through this very VPN, and an immediate restart would cut it off before the answer arrives.
restart_services() {
  (( $# > 0 )) || return 0
  if [[ "${DEFER_RESTART:-0}" != 1 ]]; then
    systemctl restart "$@"
  elif ! systemd-run --quiet --collect --on-active=3 /bin/systemctl restart "$@" >/dev/null 2>&1; then
    setsid nohup /bin/bash -c 'sleep 3; systemctl restart "$@"' _ "$@" >/dev/null 2>&1 </dev/null &
  fi
}

sync_server() {
  local active xray_clients tmp restart=()
  active="$(active_clients)"

  xray_clients="$(jq -c '[.[] | {id: .uuid, email: .id}]' <<<"$active")"
  if ! jq -e --arg t "$XRAY_TAG" --argjson want "$xray_clients" \
      '[.inbounds[] | select(.tag == $t) | .settings.clients] == [$want]' "$XRAY_CFG" >/dev/null; then
    tmp="${XRAY_CFG%.json}.clients.json"
    jq --arg t "$XRAY_TAG" --argjson want "$xray_clients" \
      '(.inbounds[] | select(.tag == $t) | .settings.clients) = $want' "$XRAY_CFG" >"$tmp"
    "$XRAY_BIN" run -test -c "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; out_fail xray_rejected "Xray rejected the updated client list."; }
    chgrp "$(service_group xray)" "$tmp"; chmod 640 "$tmp"; mv "$tmp" "$XRAY_CFG"
    restart+=(xray)
  fi

  if [[ "$ENABLE_HY" == 1 && -f "$HY_CFG" ]]; then
    local users current
    users="$(jq -r '.[] | select(.hy_pass != "") | "    \(.id): \(.hy_pass)"' <<<"$active")"
    current="$(awk '/^  userpass:/{u=1; next} u && /^    /{print; next} u{exit}' "$HY_CFG")"
    if [[ "$users" != "$current" ]]; then
      tmp="$HY_CFG.clients"
      awk -v users="$users" '
        /^  userpass:/ { print; if (users != "") print users; skip = 1; next }
        skip && /^    / { next }
        { skip = 0; print }' "$HY_CFG" >"$tmp"
      chown --reference="$HY_CFG" "$tmp"; chmod --reference="$HY_CFG" "$tmp"; mv "$tmp" "$HY_CFG"
      restart+=(hysteria-server)
    fi
  fi

  if [[ -n "$DOMAIN" && -n "${SUB_TOKEN:-}" && -d "$WEBROOT" ]]; then
    local dir="$WEBROOT/s/$SUB_TOKEN" id c links
    mkdir -p "$dir"
    find "$dir" -maxdepth 1 -type f ! -name '.*' | while IFS= read -r f; do
      jq -e --arg id "${f##*/}" 'any(.[]; .id == $id)' <<<"$active" >/dev/null || rm -f "$f"
    done
    while IFS= read -r c; do
      id="$(jq -r .id <<<"$c")"
      links="$(client_json "$c" | jq -r '[.vless, .hysteria2] | map(select(. != "")) | join("\n")')"
      printf '%s\n' "$links" | base64 -w0 >"$dir/$id"
    done < <(jq -c '.[]' <<<"$active")
    chmod -R a+rX "$WEBROOT/s"
  fi
  restart_services "${restart[@]}"
}

# Installs this script and a timer that cuts access when a client expires.
ensure_installed() {
  local self; self="$(readlink -f "${BASH_SOURCE[0]}")"
  if [[ "$self" != "$INSTALL_PATH" ]] && ! cmp -s "$self" "$INSTALL_PATH"; then
    install -D -m 755 "$self" "$INSTALL_PATH"
  fi
  if [[ ! -f /etc/systemd/system/kitsune-clients.timer ]]; then
    printf '[Unit]\nDescription=Kitsune: cut access of expired clients\n\n[Service]\nType=oneshot\nExecStart=%s sync\n' \
      "$INSTALL_PATH" >/etc/systemd/system/kitsune-clients.service
    printf '[Unit]\nDescription=Kitsune: check client expiry\n\n[Timer]\nOnCalendar=*:0/5\nPersistent=true\n\n[Install]\nWantedBy=timers.target\n' \
      >/etc/systemd/system/kitsune-clients.timer
    systemctl daemon-reload
    systemctl enable --now kitsune-clients.timer >/dev/null 2>&1 || true
  fi
}

# ---------------------------------------------------------------- commands
list() {
  local clients
  clients="$(jq -c '.clients[]' "$REGISTRY" | while IFS= read -r c; do client_json "$c"; done | jq -cs .)"
  jq -cn --argjson c "$clients" --arg ip "$SERVER_IP" --arg d "$DOMAIN" --arg sni "$SNI" \
    --argjson adblock "$([[ "$ADBLOCK" == 1 ]] && echo true || echo false)" \
    --argjson hy "$([[ "$ENABLE_HY" == 1 ]] && echo true || echo false)" \
    '{ok:true, server:{server_ip:$ip, domain:$d, reality_sni:$sni, adblock:$adblock, hysteria:$hy}, clients:$c}'
}

add() {
  local name="$1" expires="${2:-0}" id uuid hy_pass c
  name="$(sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$name")"
  [[ -n "$name" && ${#name} -le 40 && ! "$name" =~ [[:cntrl:]] ]] || out_fail invalid_name "The name must be 1 to 40 characters."
  [[ "$expires" =~ ^[0-9]+$ ]] || out_fail invalid_expiry "The expiry must be a Unix time."
  (( expires == 0 || expires > $(now) )) || out_fail invalid_expiry "The expiry is in the past."
  jq -e --arg n "$name" 'any(.clients[]; .name == $n)' "$REGISTRY" >/dev/null && out_fail name_taken "A client with this name already exists."
  id="c$(openssl rand -hex 4)"; uuid="$("$XRAY_BIN" uuid)"; hy_pass="$(openssl rand -hex 16)"
  c="$(jq -cn --arg id "$id" --arg n "$name" --arg u "$uuid" --arg p "$hy_pass" --argjson cr "$(now)" --argjson ex "$expires" \
    '{id:$id, name:$n, uuid:$u, hy_pass:$p, created:$cr, expires:$ex}')"
  jq --argjson c "$c" '.clients += [$c]' "$REGISTRY" | write_registry
  sync_server
  jq -cn --argjson c "$(client_json "$c")" '{ok:true, client:$c}'
}

revoke() {
  local id="$1"
  jq -e --arg id "$id" 'any(.clients[]; .id == $id)' "$REGISTRY" >/dev/null || out_fail not_found "No client with this id."
  jq --arg id "$id" '.clients |= map(select(.id != $id))' "$REGISTRY" | write_registry
  sync_server
  echo '{"ok":true}'
}

exec 9>/run/kitsune-clients.lock
flock -w 60 9 || out_fail busy "Another client operation is still running."

case "$CMD" in
  probe)
    if reason="$(compatible)"; then echo '{"ok":true,"compatible":true}'
    else jq -cn --arg r "$reason" '{ok:true, compatible:false, reason:$r}'; fi ;;
  list)   load_server; ensure_installed; list ;;
  add)    load_server; ensure_installed; DEFER_RESTART=1 add "${2:-}" "${3:-0}" ;;
  revoke) load_server; ensure_installed; DEFER_RESTART=1 revoke "${2:-}" ;;
  sync)   load_server; sync_server; echo '{"ok":true}' ;;
  *) out_fail unknown_command "Unknown command: $CMD" ;;
esac
