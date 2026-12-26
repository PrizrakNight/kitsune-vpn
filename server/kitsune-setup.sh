#!/usr/bin/env bash
# Kitsune server installer.
#
# Sets up Xray-core (VLESS + XHTTP + REALITY) with an optional Hysteria2 fallback,
# hardens the host and produces ready-to-import client configs.
# Supported: Debian 11+ / Ubuntu 20.04+, run as root.
#
# Usage: sudo bash kitsune-setup.sh params.env
#
# Human-readable progress is printed by default. With EVENTS=1 the script also emits
# machine-readable lines "@@KITSUNE {json}" for the Kitsune app (see PROTOCOL.md).
set -uo pipefail

PARAMS="${1:?usage: kitsune-setup.sh params.env}"
WORKDIR="$(cd -P "$(dirname "$PARAMS")" && pwd)"
# shellcheck disable=SC1090
source "$PARAMS"

: "${DOMAIN:=}" "${EMAIL:=}" "${REALITY_SNI:=auto}" "${CLIENTS:=}" "${DEFAULT_CLIENT:=main}"
: "${SSH_PORT:=22}" "${XRAY_PORT:=443}" "${HY_PORT:=443}" "${ENABLE_HY:=1}" "${HY_OBFS:=0}"
: "${ENABLE_FW:=1}" "${DISABLE_PASSWORD:=0}" "${REGENERATE:=0}" "${TEST_SITES:=}" "${ADBLOCK:=0}"
: "${EVENTS:=0}" "${SKIP:=}" "${RESUME:=0}" "${AUTO:=0}"
IFS=',' read -r -a CLIENT_LIST <<<"$CLIENTS"
IFS=',' read -r -a TEST_LIST <<<"$TEST_SITES"

STATE_DIR=/etc/kitsune
KITSUNE_LIB=/usr/local/lib/kitsune
REGISTRY="$STATE_DIR/clients.json"
SERVER_ENV="$STATE_DIR/server.env"
CLIENTS_SH="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/kitsune-clients.sh"
LEGACY_STATE=/etc/protectedvpn/state.env
STATE="$STATE_DIR/state.env"
PROGRESS="$STATE_DIR/progress"   # steps finished by an install that has not completed yet
LOG=/var/log/kitsune-setup.log
NOTES="$(mktemp)"; NOTES_TXT="$(mktemp)"
WEBROOT=/var/www/kitsune
NGINX_LOCAL_PORT=8443
XRAY_BIN=/usr/local/bin/xray
XRAY_CFG=/usr/local/etc/xray/config.json
XRAY_CFG_NEW=/usr/local/etc/xray/config.new.json   # Xray detects the config format by extension
# Versions that passed the end-to-end tests with the configs generated here. CI tries the newest
# releases every day; raise these (and the copies in kitsune-security.sh) once they pass.
# $STATE_DIR/versions.env may override them, "latest" meaning the newest release.
XRAY_VERSION=v26.12.22
HY_VERSION=v2.14.1
# shellcheck disable=SC1091
[[ -f "$STATE_DIR/versions.env" ]] && source "$STATE_DIR/versions.env"
# Third-party installers, pinned to reviewed commits and verified before they run.
XRAY_INSTALLER_URL=https://raw.githubusercontent.com/XTLS/Xray-install/9d3ad49a3294d4c1d042f1fb6a16360b4d1befd1/install-release.sh
XRAY_INSTALLER_SHA256=91fd40e9b6f222b5819f3ba91f0bfb4bb8c4d425a7c0ffe9d8b155d25ed79609
HY_INSTALLER_URL=https://raw.githubusercontent.com/apernet/hysteria/9e099131c474a699d2c310bab676d0d717c497f0/scripts/install_server.sh
HY_INSTALLER_SHA256=7eff77a205445d5a2f846b57433369e465bb767e5c228d2f3785012a6a5f3fc5
# Ad networks missing from geosite:category-ads-all; blocked together with it, subdomains included.
EXTRA_AD_DOMAINS=(
  trafficjunky.net trafficjunky.com adtng.com exosrv.com exoclick.com juicyads.com tsyndicate.com
  trafficstars.com magsrv.com realsrv.com adspyglass.com adxadserv.com
  adriver.ru betweendigital.com buzzoola.com otm-r.com videonow.ru adhigh.net
)
SNI_CANDIDATES=(dl.google.com www.samsung.com github.com www.amazon.com www.cloudflare.com www.nvidia.com)
export DEBIAN_FRONTEND=noninteractive

B=$'\e[1m'; DIM=$'\e[2m'; CY=$'\e[36m'; GR=$'\e[32m'; YE=$'\e[33m'; RD=$'\e[31m'; R0=$'\e[0m'
INTERACTIVE=0; [[ -t 1 && -r /dev/tty ]] && INTERACTIVE=1
if [[ "$EVENTS" == 1 ]]; then INTERACTIVE=0; B=; DIM=; CY=; GR=; YE=; RD=; R0=; fi

# ============================================================ JSON / events (no jq: it is installed later)
jstr() { local s="$1"; s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\t'/ }"; s="${s//$'\r'/}"; s="${s//$'\n'/\\n}"
         printf '"%s"' "$(printf '%s' "$s" | tr -d '\000-\010\013\014\016-\037')"; }
jarr_file() { local l first=1; printf '['; while IFS= read -r l; do (( first )) || printf ','; first=0; jstr "$l"; done <"$1"; printf ']'; }
notes_json() { printf '['; [[ -s "$NOTES" ]] && paste -sd, "$NOTES" | tr -d '\n'; printf ']'; }
ev() { [[ "$EVENTS" == 1 ]] && printf '@@KITSUNE %s\n' "$1"; return 0; }

[[ $EUID -eq 0 ]] || { echo "${RD}Run as root.${R0}"; exit 1; }
mkdir -p "$STATE_DIR"; chmod 700 "$STATE_DIR"; touch "$LOG"; chmod 600 "$LOG"
# Reuse keys written by the previous installer so existing client links stay valid.
[[ ! -f "$STATE" && -f "$LEGACY_STATE" ]] && cp -p "$LEGACY_STATE" "$STATE"
[[ "$REGENERATE" == 1 ]] && rm -f "$STATE" "$REGISTRY" "$SERVER_ENV"

# ============================================================ helpers
declare -gA UUIDS=() HY_PASS=()
DERIVED=(SERVER_IP SNI TARGET AUTO_SNI PRIVATE_KEY PUBLIC_KEY SHORT_ID XHTTP_PATH SUB_TOKEN HY_OBFS_PASS
         HY_SNI HY_INSECURE HY_PIN MASQ_URL MASQ_REWRITE UUIDS HY_PASS)
# shellcheck disable=SC1090
load_state() { [[ -f "$STATE" ]] && source "$STATE"; return 0; }
save_state() {
  local v
  for v in "${DERIVED[@]}"; do
    [[ -n "${!v+x}" ]] || declare -p "$v" &>/dev/null || continue
    declare -p "$v" 2>/dev/null
  done | sed -e 's/^declare -- /declare -g /' -e 's/^declare -A /declare -gA /' -e 's/^declare -x /declare -gx /' \
    | (umask 077; cat >"$STATE.tmp")
  mv "$STATE.tmp" "$STATE"; chmod 600 "$STATE"
}

# msg <info|warn|error> <code> <english text> [key=value ...]
# The app localizes by code and args; the text is the English fallback and the CLI output.
msg() {
  local level="$1" code="$2" text="$3" a="" kv; shift 3
  for kv in "$@"; do a+="${a:+,}$(jstr "${kv%%=*}"):$(jstr "${kv#*=}")"; done
  printf '{"level":"%s","code":%s,"text":%s,"args":{%s}}\n' "$level" "$(jstr "$code")" "$(jstr "$text")" "$a" >>"$NOTES"
  printf '%s\t%s\n' "$level" "$text" >>"$NOTES_TXT"
}
note()  { msg info "$@"; }
warnn() { msg warn "$@"; }
fail()  { msg error "$@"; exit 1; }
uri()   { jq -rn --arg s "$1" '$s|@uri'; }
# fetch_verified <url> <sha256> <destination>: download a file and check its SHA-256.
# Latest release tag of GitHub repository $1, read from the release page redirect: the
# GitHub API allows 60 anonymous requests an hour per address, which shared IPs run out of.
latest_release() {
  local url
  url="$(curl -fsSIL -o /dev/null -w '%{url_effective}' --max-time 15 --retry 2 "https://github.com/$1/releases/latest" 2>/dev/null)" || return 0
  [[ "$url" == */releases/tag/* ]] && printf '%s\n' "${url##*/releases/tag/}"
}

fetch_verified() {
  local attempt url="$1" mirror
  mirror="$(sed -E 's|^https://raw\.githubusercontent\.com/([^/]+/[^/]+)/([^/]+)/|https://cdn.jsdelivr.net/gh/\1@\2/|' <<<"$1")"
  for attempt in 1 2 3 4 5 6; do
    if curl -fsSL --proto '=https' --tlsv1.2 --max-time 60 -o "$3" "$url"; then
      echo "$2  $3" | sha256sum --check --status && return 0
      rm -f "$3"
      fail checksum_mismatch "Checksum mismatch for $url" url="$url"
    fi
    (( attempt == 6 )) && break
    echo "download failed (attempt $attempt of 6); trying again in $((attempt * 2)) s"
    sleep $((attempt * 2))
    [[ "$url" == "$1" ]] && url="$mirror" || url="$1"
  done
  fail download_failed "Could not download $1" url="$1"
}
# service_group <unit>: group a systemd service runs as.
service_group() {
  local g u
  g="$(systemctl show -p Group --value "$1" 2>/dev/null)"; [[ -n "$g" ]] && { echo "$g"; return; }
  u="$(systemctl show -p User --value "$1" 2>/dev/null)"; id -gn "${u:-root}" 2>/dev/null || echo root
}
# systemctl that survives systemd re-executing itself (as an upgrade of the systemd package
# does) and gives up instead of hanging when systemd does not answer.
sctl() {
  local attempt out rc
  for attempt in 1 2 3 4 5 6; do
    out="$(timeout 90 systemctl "$@" 2>&1)" && rc=0 || rc=$?
    [[ -n "$out" ]] && printf '%s\n' "$out"
    (( rc == 0 )) && return 0
    (( rc == 124 )) || grep -qiE 'transport endpoint|connection timed out|failed to connect to bus|connection reset' <<<"$out" \
      || return "$rc"
    echo "systemd is not answering (attempt $attempt of 6); retrying in 5 s"
    sleep 5
  done
  return 1
}

# wait_active <unit> <seconds>: true once the unit is running.
wait_active() {
  local waited=0
  while (( waited < $2 )); do
    systemctl is-active --quiet "$1" 2>/dev/null && return 0
    sleep 1; waited=$((waited + 1))
  done
  return 1
}

# Whether a package manager is working right now. unattended-upgrade-shutdown, which idles
# all the time, does not count.
package_manager_busy() {
  pgrep -x apt-get >/dev/null || pgrep -x apt >/dev/null || pgrep -x dpkg >/dev/null \
    || pgrep -f 'apt\.systemd\.daily|/usr/bin/unattended-upgrade( |$)' >/dev/null
}

APT_PAUSED=/run/kitsune-apt-paused

# Fresh servers often start upgrading themselves right after boot. That holds the package
# lock and may restart systemd in the middle of the install, so the timers are paused and a
# running upgrade is asked to stop between packages. resume_auto_updates undoes this.
pause_auto_updates() {
  local units=(apt-daily.timer apt-daily-upgrade.timer apt-daily.service apt-daily-upgrade.service)
  systemctl list-unit-files apt-daily.timer >/dev/null 2>&1 || return 0
  touch "$APT_PAUSED"
  timeout 30 systemctl stop "${units[@]}" 2>/dev/null || true
  local waited=0
  while package_manager_busy; do
    (( waited % 15 == 0 )) && echo "Waiting for the system's own updates to stop (${waited} s)"
    (( waited >= 900 )) && { warnn apt_busy "The system's own updates are still running; continuing anyway"; break; }
    sleep 3; waited=$((waited + 3))
  done
  (( waited > 0 )) && note apt_waited "Waited ${waited} s for the system's own updates to finish" seconds="$waited"
  return 0
}

resume_auto_updates() {
  [[ -f "$APT_PAUSED" ]] || return 0
  rm -f "$APT_PAUSED"
  timeout 30 systemctl start apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true
}

apt_install() { apt-get install -y -o Dpkg::Progress-Fancy=0 -o DPkg::Lock::Timeout=600 --no-install-recommends "$@"; }

SPIN='|/-\'
activity() {
  tail -c 400 "$LOG" 2>/dev/null | tr '\r' '\n' | sed 's/\x1b\[[0-9;]*[A-Za-z]//g' \
    | grep -av -e '^[[:space:]]*$' -e '^==== ' | tail -n1 | cut -c1-"$1"
}
print_notes() {
  local level text
  while IFS=$'\t' read -r level text; do
    case "$level" in
      warn)  echo "      ${YE}! ${text}${R0}" ;;
      error) echo "      ${RD}> ${text}${R0}" ;;
      *)     echo "      ${DIM}${text}${R0}" ;;
    esac
  done <"$NOTES_TXT"
}
step_log() { awk 'index($0,"==== ")==1{buf=""; next} {buf=buf $0 "\n"} END{printf "%s", buf}' "$LOG"; }

TOTAL=0; CUR=0
# Identifies the scripts and settings of this run: finished steps are only reused when both match.
run_fingerprint() {
  { cat "$(readlink -f "${BASH_SOURCE[0]}")" "$CLIENTS_SH"
    printf '%s\n' "$DOMAIN" "$EMAIL" "$REALITY_SNI" "$DEFAULT_CLIENT" "$CLIENTS" "$SSH_PORT" "$XRAY_PORT" "$HY_PORT" \
      "$ENABLE_HY" "$HY_OBFS" "$ENABLE_FW" "$DISABLE_PASSWORD" "$TEST_SITES" "$ADBLOCK"
  } | sha256sum | cut -d' ' -f1
}

# Keeps the finished steps of the previous run with RESUME=1; otherwise starts from scratch.
init_progress() {
  local id; id="$(run_fingerprint)"
  [[ "$RESUME" == 1 && "$REGENERATE" != 1 && "$(head -n1 "$PROGRESS" 2>/dev/null)" == "$id" ]] && return 0
  printf '%s\n' "$id" >"$PROGRESS"
}

# Seconds step $1 took in the run being resumed; empty when it has to run.
finished_in() { awk -v id="$1" 'NR > 1 && $1 == id {print $2; exit}' "$PROGRESS"; }

run_step() { # $1 = title, $2 = function, $3 = 1 if the step may be skipped
  local title="$1" fn="$2" skippable="${3:-0}" rc pid start i el cols w act ans na tl
  local skip_json; skip_json=$([[ "$skippable" == 1 ]] && echo true || echo false)
  CUR=$((CUR + 1))
  echo
  echo "${B}${CY}[$CUR/$TOTAL]${R0} ${B}$title${R0}"
  ev "{\"e\":\"step\",\"i\":$CUR,\"n\":$TOTAL,\"id\":$(jstr "$fn"),\"title\":$(jstr "$title"),\"skippable\":$skip_json}"
  if [[ " $SKIP " == *" $fn "* && "$skippable" == 1 ]]; then
    echo "  Skipped on request."; ev "{\"e\":\"skipped\",\"i\":$CUR,\"id\":$(jstr "$fn")}"; return 0
  fi
  el="$(finished_in "$fn")"
  if [[ -n "$el" ]]; then
    echo "  ${GR}[OK]${R0} already done"
    ev "{\"e\":\"ok\",\"i\":$CUR,\"id\":$(jstr "$fn"),\"sec\":$el,\"notes\":[]}"; return 0
  fi
  while true; do
    : >"$NOTES"; : >"$NOTES_TXT"
    printf '\n==== %s  %s\n' "$(date '+%F %T')" "$title" >>"$LOG"
    ( set -Eeo pipefail
      trap 'echo "!! Error on line $LINENO: $BASH_COMMAND" >&2' ERR
      # shellcheck disable=SC2034
      { trace_depth=$(( ${#FUNCNAME[@]} + 1 )); trace_sub=$BASH_SUBSHELL; }
      set -T
      trap '(( ${#FUNCNAME[@]} == trace_depth && BASH_SUBSHELL == trace_sub )) && printf "> %s\n" "$BASH_COMMAND" >&2' DEBUG
      "$fn" ) >>"$LOG" 2>&1 &
    pid=$!; start=$SECONDS; i=0; act=""
    cols=$(tput cols 2>/dev/null || echo 100); w=$(( cols - 22 )); (( w < 20 )) && w=20
    while kill -0 "$pid" 2>/dev/null; do
      if [[ "$EVENTS" == 1 ]] && (( i % 4 == 0 )); then
        na="$(activity 90)"
        [[ -n "$na" && "$na" != "$act" ]] && { act="$na"; ev "{\"e\":\"activity\",\"i\":$CUR,\"text\":$(jstr "$act")}"; }
      fi
      if (( INTERACTIVE )); then
        (( i % 4 == 0 )) && act="$(activity "$w")"
        printf '\r\e[K  %s %s%3ds%s  %s%s%s' "${SPIN:i%4:1}" "$DIM" $((SECONDS - start)) "$R0" "$DIM" "$act" "$R0"
      fi
      i=$((i + 1)); sleep 0.25
    done
    rc=0; wait "$pid" || rc=$?
    load_state
    el=$((SECONDS - start))
    (( INTERACTIVE )) && printf '\r\e[K'
    if (( rc == 0 )); then
      echo "  ${GR}[OK]${R0} done in ${el}s"
      echo "$fn $el" >>"$PROGRESS"
      print_notes
      ev "{\"e\":\"ok\",\"i\":$CUR,\"id\":$(jstr "$fn"),\"sec\":$el,\"notes\":$(notes_json)}"
      return 0
    fi
    echo "  ${RD}[FAILED]${R0} step failed (code $rc, ${el}s)"
    print_notes
    echo "  ${DIM}--- last log lines ---${R0}"
    step_log | tail -n 12 | sed "s/^/  ${DIM}| /;s/\$/${R0}/"
    if [[ "$EVENTS" == 1 ]]; then
      tl="$(mktemp)"; step_log | tail -n 15 >"$tl"
      ev "{\"e\":\"fail\",\"i\":$CUR,\"id\":$(jstr "$fn"),\"code\":$rc,\"sec\":$el,\"skippable\":$skip_json,\"notes\":$(notes_json),\"log\":$(jarr_file "$tl")}"
      rm -f "$tl"; exit 10
    fi
    if (( ! INTERACTIVE )) || [[ "$AUTO" == 1 ]]; then echo "  Full log: $LOG"; exit 10; fi
    while true; do
      if [[ "$skippable" == 1 ]]; then
        read -r -p "  ${B}[R]${R0} retry  ${B}[L]${R0} step log  ${B}[S]${R0} skip  ${B}[A]${R0} abort > " ans </dev/tty
      else
        read -r -p "  ${B}[R]${R0} retry  ${B}[L]${R0} step log  ${B}[A]${R0} abort > " ans </dev/tty
      fi
      case "${ans,,}" in
        r|"") echo "  ${CY}Retrying...${R0}"; break ;;
        l) step_log | tail -n 80 | sed "s/^/  | /" ;;
        s) [[ "$skippable" == 1 ]] && { echo "  ${YE}Step skipped.${R0}"; return 0; } ;;
        a) echo "  Aborted. Full log: $LOG"; exit 20 ;;
      esac
    done
  done
}

# ============================================================ steps
check_os_version() {
  local major="${VERSION_ID%%.*}"
  case "$ID" in
    debian) (( ${major:-0} >= 11 )) || fail os_too_old "Debian 11 or newer is required, found: $PRETTY_NAME" os="$PRETTY_NAME" ;;
    ubuntu) (( ${major:-0} >= 20 )) || fail os_too_old "Ubuntu 20.04 or newer is required, found: $PRETTY_NAME" os="$PRETTY_NAME" ;;
  esac
  local virt; virt="$(systemd-detect-virt 2>/dev/null || true)"
  case "$virt" in
    openvz|lxc|lxc-libvirt)
      warnn container_vps "This VPS is a $virt container: the firewall and TCP BBR may not work. A KVM VPS is recommended." virt="$virt" ;;
  esac
}

# Share of CPU time the hypervisor took away from this server over two seconds, in percent.
cpu_steal() {
  local -a before after
  read -ra before < <(awk '/^cpu /{print $2+$3+$4+$5+$6+$7+$8+$9, $9}' /proc/stat)
  sleep 2
  read -ra after < <(awk '/^cpu /{print $2+$3+$4+$5+$6+$7+$8+$9, $9}' /proc/stat)
  local total=$(( after[0] - before[0] )) steal=$(( after[1] - before[1] ))
  if (( total > 0 )); then echo $(( steal * 100 / total )); else echo 0; fi
}

check_resources() {
  local ram swap disk_mb cpus steal
  ram="$(free -m | awk '/^Mem:/{print $2}')"
  swap="$(free -m | awk '/^Swap:/{print $2}')"
  disk_mb="$(df -Pm / | awk 'NR==2{print $4}')"
  cpus="$(nproc)"
  steal="$(cpu_steal)"
  note resources "CPU: $cpus, RAM: ${ram} MB, swap: ${swap} MB, free disk: $((disk_mb / 1024)) GB" \
    cpus="$cpus" ram_mb="$ram" swap_mb="$swap" disk_free_mb="$disk_mb" steal="$steal"
  (( disk_mb >= 1200 )) || fail disk_full "Only ${disk_mb} MB of disk space is free; at least 1.2 GB is needed." disk_free_mb="$disk_mb"
  (( ram >= 400 )) || fail ram_too_low "The server has ${ram} MB of memory; at least 512 MB is needed." ram_mb="$ram"
  (( ram >= 900 )) || warnn ram_low "Only ${ram} MB of memory: the install will be slow, and a swap file is added." ram_mb="$ram"
  if (( ram < 1800 && swap < 256 && disk_mb > 3000 )); then add_swap; fi
  (( steal < 30 )) || warnn cpu_throttled "The hosting gives this server only part of a CPU core right now (${steal}% taken away). The install may take 10-20 minutes; Kitsune keeps waiting." steal="$steal"
}

# One gigabyte of swap keeps package upgrades and Xray from running out of memory on small plans.
add_swap() {
  local file=/swapfile-kitsune
  [[ -f "$file" ]] || {
    fallocate -l 1G "$file" 2>/dev/null || dd if=/dev/zero of="$file" bs=1M count=1024 status=none
    chmod 600 "$file"; mkswap -q "$file" >/dev/null
  }
  swapon "$file" 2>/dev/null || { rm -f "$file"; return 0; }
  grep -q "^$file " /etc/fstab || echo "$file none swap sw 0 0" >>/etc/fstab
  note swap_added "Added a 1 GB swap file so the server does not run out of memory"
}

step_preflight() {
  relax_ssh_penalties
  [[ -r "$CLIENTS_SH" ]] || fail clients_script_missing "kitsune-clients.sh must be next to kitsune-setup.sh."
  [[ -r /etc/os-release ]] || fail os_unknown "Cannot detect the operating system."
  . /etc/os-release
  case "${ID:-}" in debian|ubuntu) ;; *) fail os_unsupported "Debian or Ubuntu is required, found: ${PRETTY_NAME:-?}" os="${PRETTY_NAME:-?}" ;; esac
  case "$(uname -m)" in x86_64|aarch64|armv8*) ;; *) fail arch_unsupported "Unsupported architecture: $(uname -m)" arch="$(uname -m)" ;; esac
  note os "OS: $PRETTY_NAME, $(uname -m), kernel $(uname -r)" os="$PRETTY_NAME" arch="$(uname -m)" kernel="$(uname -r)"
  check_os_version
  check_resources
  timedatectl set-ntp true >/dev/null 2>&1 || true
  if pgrep -x x-ui >/dev/null || systemctl is-active --quiet x-ui 2>/dev/null; then
    warnn xui_detected "An x-ui/3x-ui panel is running and may occupy port $XRAY_PORT. If the Xray step fails, stop it: systemctl disable --now x-ui" port="$XRAY_PORT"
  fi
}

step_packages() {
  pause_auto_updates
  dpkg --configure -a --force-confdef --force-confold || true
  apt-get update -o Acquire::Retries=3
  local pk=(curl wget jq openssl qrencode ca-certificates unzip iproute2 procps unattended-upgrades fail2ban python3-systemd)
  [[ "$ENABLE_FW" == 1 ]] && pk+=(ufw)
  [[ -n "$DOMAIN" ]] && pk+=(nginx certbot)
  apt_install "${pk[@]}"
  note packages "Packages installed or verified: ${#pk[@]}" count="${#pk[@]}"
}

step_network() {
  SERVER_IP="$(curl -4 -fsS --max-time 8 https://api.ipify.org || curl -4 -fsS --max-time 8 https://ifconfig.me || true)"
  [[ "$SERVER_IP" =~ ^[0-9]+(\.[0-9]+){3}$ ]] || SERVER_IP="$(hostname -I | awk '{print $1}')"
  [[ -n "$SERVER_IP" ]] || fail no_public_ip "Cannot detect the public IPv4 address."
  note ip "Public IP: $SERVER_IP" ip="$SERVER_IP"
  if [[ -n "$DOMAIN" ]]; then
    local r; r="$(getent ahostsv4 "$DOMAIN" | awk '{print $1; exit}' || true)"
    [[ "$r" == "$SERVER_IP" ]] || fail dns_mismatch "The A record of $DOMAIN points to '${r:-none}' instead of $SERVER_IP. Fix DNS (no proxying in Cloudflare), wait a few minutes and retry." domain="$DOMAIN" resolved="${r:-}" ip="$SERVER_IP"
    note dns_ok "DNS: $DOMAIN -> $SERVER_IP" domain="$DOMAIN" ip="$SERVER_IP"
  fi
  cat >/etc/sysctl.d/99-kitsune.conf <<'EOF'
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.ipv4.tcp_fastopen = 3
EOF
  sysctl --system >/dev/null 2>&1 || true
  note bbr "TCP congestion control: $(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)" algo="$(sysctl -n net.ipv4.tcp_congestion_control 2>/dev/null)"
  save_state
}

step_xray_install() {
  local inst="$KITSUNE_LIB/xray-install.sh"
  mkdir -p "$KITSUNE_LIB"
  fetch_verified "$XRAY_INSTALLER_URL" "$XRAY_INSTALLER_SHA256" "$inst"
  chmod 700 "$inst"
  local tag="$XRAY_VERSION"
  [[ "$tag" == latest ]] && tag="$(latest_release XTLS/Xray-core)"
  [[ "$tag" == v* ]] || fail download_failed "Could not find the latest Xray release." url="github.com/XTLS/Xray-core"
  bash "$inst" install --version "$tag"
  [[ -x "$XRAY_BIN" ]] || fail xray_install_failed "Xray was not installed."
  local version; version="$("$XRAY_BIN" version 2>/dev/null | awk 'NR==1')"
  note xray_version "$version" version="$(awk '{print $2}' <<<"$version")"
  install_geodata_updater
  if "$KITSUNE_LIB/update-geodata.sh"; then
    note geodata_updated "Rule lists updated (ads, countries)"
  else
    warnn geodata_stale "Rule lists could not be updated; the ones bundled with Xray are used"
  fi
}

# Daily refresh of the geosite/geoip lists used for ad blocking and routing. The Xray installer
# verifies the downloads against their published SHA-256; services restart only on change.
install_geodata_updater() {
  cat >"$KITSUNE_LIB/update-geodata.sh" <<'SH'
#!/usr/bin/env bash
set -u
dir=/usr/local/share/xray
before="$(sha256sum "$dir"/geoip.dat "$dir"/geosite.dat 2>/dev/null)"
bash /usr/local/lib/kitsune/xray-install.sh update-geodata >/dev/null 2>&1 || exit 1
after="$(sha256sum "$dir"/geoip.dat "$dir"/geosite.dat 2>/dev/null)"
[[ "$before" == "$after" ]] || systemctl try-restart xray hysteria-server 2>/dev/null || true
SH
  chmod 700 "$KITSUNE_LIB/update-geodata.sh"
  printf '[Unit]\nDescription=Kitsune: refresh rule lists\nAfter=network-online.target\nWants=network-online.target\n\n[Service]\nType=oneshot\nExecStart=%s\n' \
    "$KITSUNE_LIB/update-geodata.sh" >/etc/systemd/system/kitsune-geodata.service
  printf '[Unit]\nDescription=Kitsune: refresh rule lists daily\n\n[Timer]\nOnCalendar=daily\nRandomizedDelaySec=2h\nPersistent=true\n\n[Install]\nWantedBy=timers.target\n' \
    >/etc/systemd/system/kitsune-geodata.timer
  sctl daemon-reload
  sctl enable --now kitsune-geodata.timer >/dev/null 2>&1 || true
}

probe_sni() { # prints the TLS handshake time in ms, or nothing
  curl -sS -o /dev/null --max-time 6 --tlsv1.3 --http2 -w '%{http_version} %{time_appconnect}\n' "https://$1" 2>/dev/null \
    | awk '$1=="2"{printf "%d\n", $2*1000}' || true
}

step_secrets() {
  if [[ -z "${PRIVATE_KEY:-}" || -z "${PUBLIC_KEY:-}" ]]; then
    local keys; keys="$($XRAY_BIN x25519)"
    # Output labels changed across Xray versions: "Private key"/"PrivateKey", "Public key"/"Password (PublicKey)".
    PRIVATE_KEY="$(awk -F': ' '/^Private/{print $2; exit}' <<<"$keys" | tr -d '[:space:]')"
    PUBLIC_KEY="$(awk -F': ' '/^(Public|Password)/{print $2; exit}' <<<"$keys" | tr -d '[:space:]')"
    note keys_new "Generated new REALITY keys"
  else
    note keys_reused "Reusing saved keys (client links stay the same)"
  fi
  [[ -n "$PRIVATE_KEY" && -n "$PUBLIC_KEY" ]] || fail x25519_failed "Failed to generate x25519 keys."
  : "${SHORT_ID:=$(openssl rand -hex 8)}"
  : "${XHTTP_PATH:=/$(openssl rand -hex 6)}"
  : "${SUB_TOKEN:=$(openssl rand -hex 12)}"
  : "${HY_OBFS_PASS:=$(openssl rand -hex 16)}"
  seed_registry

  if [[ -n "$DOMAIN" ]]; then
    SNI="$DOMAIN"; TARGET="127.0.0.1:$NGINX_LOCAL_PORT"
    note sni_self_steal "Camouflage: self-steal behind your own site $DOMAIN" domain="$DOMAIN"
  else
    if [[ "$REALITY_SNI" == auto ]]; then
      if [[ -z "${AUTO_SNI:-}" ]] || [[ -z "$(probe_sni "$AUTO_SNI")" ]]; then
        local best="" bt=999999 s t
        for s in "${SNI_CANDIDATES[@]}"; do
          t="$(probe_sni "$s")"; echo "probe $s: ${t:-fail}"
          [[ -n "$t" ]] && (( t < bt )) && { bt=$t; best=$s; }
        done
        [[ -n "$best" ]] || fail no_sni_candidates "No candidate site answered over TLS 1.3 + HTTP/2. Set the camouflage site manually."
        AUTO_SNI="$best"
      fi
      SNI="$AUTO_SNI"
      note sni_auto "Camouflage site picked automatically: $SNI" sni="$SNI"
    else
      SNI="$REALITY_SNI"
      [[ -n "$(probe_sni "$SNI")" ]] || warnn sni_unreachable "$SNI did not answer over TLS 1.3 + HTTP/2; REALITY may not work with it." sni="$SNI"
      note sni_manual "Camouflage site: $SNI" sni="$SNI"
    fi
    TARGET="$SNI:443"
    warnn no_domain "Without your own domain the camouflage is weaker. A self-steal domain is recommended."
  fi
  save_state
}

# OpenSSH 9.8+ refuses an address for up to 10 minutes after aborted or failed sign-ins. A phone
# that reconnects after network changes trips it easily; fail2ban protects SSH instead.
relax_ssh_penalties() {
  local current
  current=$(sshd -T 2>/dev/null | awk '$1=="persourcepenalties"{print $2; exit}')
  [[ -n $current && $current != no ]] || return 0
  local conf=/etc/ssh/sshd_config.d/00-kitsune-penalties.conf
  grep -qiE '^\s*Include\s+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config || return 0
  printf 'PerSourcePenalties no\n' >"$conf"
  if sshd -t 2>/dev/null; then
    systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null \
      || { [[ -s /run/sshd.pid ]] && kill -HUP "$(cat /run/sshd.pid)"; } || true
    note ssh_penalties_off "OpenSSH connection penalties turned off; fail2ban guards SSH"
  else
    rm -f "$conf"
  fi
}

# Creates the client registry on the first install. Clients from an older install keep their
# credentials, so their existing links stay valid. Later installs never touch the registry.
seed_registry() {
  if [[ -f "$REGISTRY" ]]; then
    note clients_kept "Keeping existing clients: $(jq -r '[.clients[].name] | join(", ")' "$REGISTRY")" \
      names="$(jq -r '[.clients[].name] | join(", ")' "$REGISTRY")"
    return
  fi
  local entries=() n now; now="$(date +%s)"
  entry() { jq -cn --arg id "$1" --arg n "$2" --arg u "$3" --arg p "$4" --argjson cr "$now" \
    '{id:$id, name:$n, uuid:$u, hy_pass:$p, created:$cr, expires:0}'; }
  if (( ${#UUIDS[@]} )); then
    for n in "${!UUIDS[@]}"; do entries+=("$(entry "$n" "$n" "${UUIDS[$n]}" "${HY_PASS[$n]:-$(openssl rand -hex 16)}")"); done
  elif (( ${#CLIENT_LIST[@]} )); then
    for n in "${CLIENT_LIST[@]}"; do entries+=("$(entry "$n" "$n" "$($XRAY_BIN uuid)" "$(openssl rand -hex 16)")"); done
  else
    entries+=("$(entry "c$(openssl rand -hex 4)" "$DEFAULT_CLIENT" "$($XRAY_BIN uuid)" "$(openssl rand -hex 16)")")
  fi
  printf '%s\n' "${entries[@]}" | jq -s '{version: 1, clients: .}' | (umask 077; cat >"$REGISTRY")
  note clients "Clients: $(jq -r '[.clients[].name] | join(", ")' "$REGISTRY")" names="$(jq -r '[.clients[].name] | join(", ")' "$REGISTRY")"
}

# Clients that currently have access, as a JSON array.
active_clients() { jq -c --argjson now "$(date +%s)" '[.clients[] | select(.expires == 0 or .expires > $now)]' "$REGISTRY"; }

step_site() {
  mkdir -p "$WEBROOT/.well-known/acme-challenge"
  if [[ ! -f "$WEBROOT/index.html" ]]; then
    cat >"$WEBROOT/index.html" <<EOF
<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${DOMAIN}</title><style>body{font-family:system-ui,sans-serif;max-width:720px;margin:10vh auto;padding:0 20px;color:#222;line-height:1.6}h1{font-weight:600}footer{margin-top:4em;color:#888;font-size:.9em}</style></head>
<body><h1>Notes &amp; field recordings</h1><p>A small personal space for travel notes, photos and ambient recordings. New entries are added occasionally.</p>
<p>The archive is being migrated to a new storage backend, so older posts are temporarily offline.</p><footer>&copy; $(date +%Y) ${DOMAIN}</footer></body></html>
EOF
  fi
  rm -f /etc/nginx/sites-enabled/default
  write_nginx 0
  sctl enable --now nginx; sctl reload nginx
  [[ "$ENABLE_FW" == 1 ]] && command -v ufw >/dev/null && ufw allow 80/tcp
  if [[ ! -f "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" ]]; then
    local em=(--register-unsafely-without-email); [[ -n "$EMAIL" ]] && em=(-m "$EMAIL")
    certbot certonly --webroot -w "$WEBROOT" -d "$DOMAIN" --agree-tos --non-interactive "${em[@]}" \
      || fail cert_failed "Let's Encrypt did not issue a certificate. Make sure port 80/tcp is open at your hosting provider and retry." domain="$DOMAIN"
    note cert_issued "Let's Encrypt certificate issued" domain="$DOMAIN"
  else
    note cert_exists "Let's Encrypt certificate already present (auto-renewal on)" domain="$DOMAIN"
  fi
  write_nginx 1
  sctl reload nginx
  note site "Camouflage site: https://$DOMAIN" domain="$DOMAIN"
}

write_nginx() { # $1 = 1 to add the TLS server block
  cat >/etc/nginx/sites-available/kitsune <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};
    server_tokens off;
    location /.well-known/acme-challenge/ { root ${WEBROOT}; }
    location / { return 301 https://\$host\$request_uri; }
}
EOF
  if [[ "$1" == 1 ]]; then
    cat >>/etc/nginx/sites-available/kitsune <<EOF

server {
    listen 127.0.0.1:${NGINX_LOCAL_PORT} ssl http2;
    server_name ${DOMAIN};
    ssl_certificate     /etc/letsencrypt/live/${DOMAIN}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${DOMAIN}/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_session_cache shared:SSL:10m;
    server_tokens off;
    root ${WEBROOT};
    index index.html;
    location /s/ { default_type text/plain; add_header Cache-Control "no-store"; }
    location / { try_files \$uri \$uri/ =404; }
}
EOF
  fi
  ln -sf /etc/nginx/sites-available/kitsune /etc/nginx/sites-enabled/kitsune
  nginx -t || fail nginx_config "nginx rejected the configuration (see the step log)."
}

step_xray_config() {
  local clients
  clients="$(active_clients | jq -c '[.[] | {id: .uuid, email: .id}]')"
  jq -n --argjson clients "$clients" --argjson port "$XRAY_PORT" \
    --arg path "$XHTTP_PATH" --arg target "$TARGET" --arg sni "$SNI" --arg pk "$PRIVATE_KEY" --arg sid "$SHORT_ID" \
    --argjson adblock "$([[ "$ADBLOCK" == 1 ]] && echo true || echo false)" \
    --argjson ads "$(printf '%s\n' "${EXTRA_AD_DOMAINS[@]}" | jq -R '"domain:" + .' | jq -cs '["geosite:category-ads-all"] + .')" '
  {
    log: { loglevel: "warning", access: "none", dnsLog: false },
    dns: {
      servers: ["https+local://1.1.1.1/dns-query", "https+local://8.8.8.8/dns-query", "https+local://9.9.9.9/dns-query"],
      queryStrategy: "UseIPv4", disableCache: false
    },
    inbounds: [{
      tag: "vless-xhttp-reality", listen: "0.0.0.0", port: $port, protocol: "vless",
      settings: { clients: $clients, decryption: "none" },
      streamSettings: {
        network: "xhttp", xhttpSettings: { path: $path, mode: "auto" },
        security: "reality",
        realitySettings: { show: false, target: $target, xver: 0, serverNames: [$sni], privateKey: $pk, shortIds: [$sid] }
      },
      sniffing: { enabled: true, destOverride: ["http","tls","quic"], routeOnly: true }
    }],
    outbounds: [
      { protocol: "freedom", tag: "direct", streamSettings: { sockopt: { domainStrategy: "UseIPv4" } } },
      { protocol: "blackhole", tag: "block" }
    ],
    routing: { domainStrategy: "IPIfNonMatch", rules: (
      (if $adblock then [ { type: "field", domain: $ads, outboundTag: "block" } ] else [] end) + [
      { type: "field", ip: ["geoip:private"], outboundTag: "block" },
      { type: "field", protocol: ["bittorrent"], outboundTag: "block" }
    ])}
  }' >"$XRAY_CFG_NEW"
  "$XRAY_BIN" run -test -c "$XRAY_CFG_NEW" || fail xray_config_rejected "Xray rejected the generated config (see the step log)."
  chgrp "$(service_group xray)" "$XRAY_CFG_NEW"; chmod 640 "$XRAY_CFG_NEW"
  mv "$XRAY_CFG_NEW" "$XRAY_CFG"
  local busy proc
  busy="$(ss -H -ltnp "sport = :$XRAY_PORT" | grep -v '"xray"' || true)"
  if [[ -n "$busy" ]]; then
    proc="$(grep -o 'users:(("[^"]*"' <<<"$busy" | head -n1 | cut -d'"' -f2)"
    fail port_busy "Port $XRAY_PORT/tcp is used by '$proc'. Stop that service and retry." port="$XRAY_PORT" proto=tcp process="$proc"
  fi
  sctl enable xray; sctl restart xray
  wait_active xray 20 || { journalctl -u xray -n 20 --no-pager; fail xray_not_running "Xray did not start."; }
  note xray_listening "VLESS + XHTTP + REALITY listens on ${XRAY_PORT}/tcp, access logs disabled" port="$XRAY_PORT"
  note dns_doh "Server DNS: encrypted DoH only (Cloudflare, Google, Quad9); the provider's resolver is not used"
  [[ "$ADBLOCK" == 1 ]] && note adblock_on "Ad and tracker blocking enabled"
  return 0
}

step_hysteria() {
  local inst bin arch tag; inst="$(mktemp)"; bin="$(mktemp)"
  case "$(uname -m)" in x86_64) arch=amd64 ;; *) arch=arm64 ;; esac
  tag="app/$HY_VERSION"
  [[ "$HY_VERSION" == latest ]] && tag="$(latest_release apernet/hysteria | sed 's|%2F|/|g')"
  [[ "$tag" == app/v* ]] || fail download_failed "Could not find the latest Hysteria2 release." url="github.com/apernet/hysteria"
  local sum; sum="$(curl -fsSL --retry 3 "https://github.com/apernet/hysteria/releases/download/$tag/hashes.txt" \
    | awk -v f="build/hysteria-linux-$arch" '$2==f{print $1}')"
  [[ "$sum" =~ ^[0-9a-f]{64}$ ]] || fail download_failed "Could not read Hysteria2 release checksums." url="hashes.txt"
  fetch_verified "https://github.com/apernet/hysteria/releases/download/$tag/hysteria-linux-$arch" "$sum" "$bin"
  fetch_verified "$HY_INSTALLER_URL" "$HY_INSTALLER_SHA256" "$inst"
  bash "$inst" --local "$bin"; rm -f "$inst" "$bin"
  command -v hysteria >/dev/null || fail hy_install_failed "Hysteria2 was not installed."
  mkdir -p /etc/hysteria
  if [[ -n "$DOMAIN" ]]; then
    install -m 640 "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" /etc/hysteria/cert.pem
    install -m 640 "/etc/letsencrypt/live/$DOMAIN/privkey.pem"   /etc/hysteria/key.pem
    HY_SNI="$DOMAIN"; HY_INSECURE=0; HY_PIN=""
    MASQ_URL="https://127.0.0.1:${NGINX_LOCAL_PORT}/"; MASQ_REWRITE=false
    mkdir -p /etc/letsencrypt/renewal-hooks/deploy
    cat >/etc/letsencrypt/renewal-hooks/deploy/kitsune.sh <<EOF
#!/bin/sh
install -m 640 /etc/letsencrypt/live/${DOMAIN}/fullchain.pem /etc/hysteria/cert.pem
install -m 640 /etc/letsencrypt/live/${DOMAIN}/privkey.pem   /etc/hysteria/key.pem
chown root:hysteria /etc/hysteria/cert.pem /etc/hysteria/key.pem 2>/dev/null || true
systemctl reload nginx; systemctl restart hysteria-server
EOF
    chmod +x /etc/letsencrypt/renewal-hooks/deploy/kitsune.sh
  else
    HY_SNI="$SNI"; HY_INSECURE=1
    if [[ ! -s /etc/hysteria/cert.pem ]] || ! openssl x509 -in /etc/hysteria/cert.pem -noout -subject | grep "CN *= *$HY_SNI" >/dev/null; then
      openssl req -x509 -nodes -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -days 3650 \
        -keyout /etc/hysteria/key.pem -out /etc/hysteria/cert.pem -subj "/CN=$HY_SNI"
    fi
    HY_PIN="$(openssl x509 -in /etc/hysteria/cert.pem -noout -fingerprint -sha256 | cut -d= -f2 | tr -d ':' | tr 'A-F' 'a-f')"
    MASQ_URL="https://$HY_SNI/"; MASQ_REWRITE=true
  fi
  # The service runs as the "hysteria" user, which needs group read access.
  id hysteria >/dev/null 2>&1 || fail hy_user_missing "The Hysteria2 installer did not create the hysteria user."
  chown root:hysteria /etc/hysteria /etc/hysteria/cert.pem /etc/hysteria/key.pem
  chmod 750 /etc/hysteria; chmod 640 /etc/hysteria/cert.pem /etc/hysteria/key.pem
  {
    echo "listen: :$HY_PORT"
    echo "tls:"; echo "  cert: /etc/hysteria/cert.pem"; echo "  key: /etc/hysteria/key.pem"
    echo "auth:"; echo "  type: userpass"; echo "  userpass:"
    active_clients | jq -r '.[] | select(.hy_pass != "") | "    \(.id): \(.hy_pass)"'
    if [[ "$HY_OBFS" == 1 ]]; then
      echo "obfs:"; echo "  type: salamander"; echo "  salamander:"; echo "    password: $HY_OBFS_PASS"
    fi
    if [[ "$ADBLOCK" == 1 ]]; then
      echo "acl:"; echo "  inline:"; echo "    - reject(geosite:category-ads-all)"
      printf '    - reject(suffix:%s)\n' "${EXTRA_AD_DOMAINS[@]}"
      echo "  geosite: /usr/local/share/xray/geosite.dat"; echo "  geoip: /usr/local/share/xray/geoip.dat"
    fi
    echo "resolver:"; echo "  type: https"; echo "  https:"
    echo "    addr: 1.1.1.1:443"; echo "    timeout: 10s"; echo "    sni: cloudflare-dns.com"; echo "    insecure: false"
    echo "masquerade:"; echo "  type: proxy"; echo "  proxy:"
    echo "    url: $MASQ_URL"; echo "    rewriteHost: $MASQ_REWRITE"; echo "    insecure: true"
  } >/etc/hysteria/config.yaml
  chmod 640 /etc/hysteria/config.yaml; chown root:hysteria /etc/hysteria/config.yaml 2>/dev/null || true
  mkdir -p /etc/systemd/system/hysteria-server.service.d
  printf '[Service]\nEnvironment=HYSTERIA_LOG_LEVEL=warn\n' >/etc/systemd/system/hysteria-server.service.d/override.conf
  sctl daemon-reload
  local busy; busy="$(ss -H -lunp "sport = :$HY_PORT" | grep -v '"hysteria"' || true)"
  [[ -z "$busy" ]] || fail port_busy "Port $HY_PORT/udp is used by another process." port="$HY_PORT" proto=udp process=""
  sctl enable hysteria-server; sctl restart hysteria-server
  wait_active hysteria-server 20 || { journalctl -u hysteria-server -n 20 --no-pager; fail hy_not_running "Hysteria2 did not start."; }
  note hy_listening "Hysteria2 listens on ${HY_PORT}/udp$([[ "$HY_OBFS" == 1 ]] && echo ', Salamander obfuscation on')" port="$HY_PORT" obfs="$HY_OBFS"
  save_state
}

# Ports sshd listens on, plus the one the app connected to: behind NAT or port forwarding
# they differ, and closing either would lock the user out.
ssh_ports() {
  { echo "$SSH_PORT"; sshd -T 2>/dev/null | awk '$1=="port"{print $2}'; } | sort -un
}

step_firewall() {
  local p
  for p in $(ssh_ports); do ufw allow "$p/tcp"; done
  ufw allow "$XRAY_PORT/tcp"
  [[ "$ENABLE_HY" == 1 ]] && ufw allow "$HY_PORT/udp"
  [[ -n "$DOMAIN" ]] && ufw allow 80/tcp
  ufw --force enable
  note firewall_ports "Open: SSH $SSH_PORT/tcp, VLESS $XRAY_PORT/tcp$([[ "$ENABLE_HY" == 1 ]] && echo ", Hysteria2 $HY_PORT/udp")$([[ -n "$DOMAIN" ]] && echo ", 80/tcp (Let's Encrypt)")" \
    ssh="$SSH_PORT" vless="$XRAY_PORT" hy="$([[ "$ENABLE_HY" == 1 ]] && echo "$HY_PORT")" http="$([[ -n "$DOMAIN" ]] && echo 80)"
}

step_hardening() {
  mkdir -p /etc/fail2ban/jail.d
  rm -f /etc/fail2ban/jail.d/protectedvpn.local
  printf '[DEFAULT]\nignoreip = 127.0.0.1/8 ::1\n\n[sshd]\nenabled = true\nbackend = systemd\nmode = normal\nport = %s\nmaxretry = 8\nfindtime = 10m\nbantime = 30m\n' \
    "$(ssh_ports | paste -sd, -)" >/etc/fail2ban/jail.d/kitsune.local
  sctl enable --quiet fail2ban
  sctl restart --no-block fail2ban || warnn fail2ban_failed "fail2ban did not start (not critical)."
  printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' >/etc/apt/apt.conf.d/20auto-upgrades
  note hardening "fail2ban for SSH and automatic security updates enabled"
  if [[ "$DISABLE_PASSWORD" == 1 ]]; then
    if grep -qiE '^\s*Include\s+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config; then
      printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin prohibit-password\n' >/etc/ssh/sshd_config.d/00-kitsune.conf
      if sshd -t; then
        systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true
        note ssh_password_off "SSH password login disabled: key only"
      else
        rm -f /etc/ssh/sshd_config.d/00-kitsune.conf; warnn sshd_test_failed "sshd -t failed; password login was left enabled."
      fi
    else
      warnn no_sshd_include "sshd_config has no Include for sshd_config.d; password login was not disabled automatically."
    fi
  fi
}

step_links() {
  local OUT="$WORKDIR/out" listing n c
  write_server_env
  bash "$CLIENTS_SH" sync >/dev/null || fail clients_failed "Client access could not be updated."
  listing="$(bash "$CLIENTS_SH" list)"
  jq -e '.ok' <<<"$listing" >/dev/null || fail clients_failed "Client configs could not be generated: $(jq -r '.error // empty' <<<"$listing")"
  rm -rf "$OUT"; mkdir -p "$OUT"; chmod 700 "$OUT"
  while IFS= read -r c; do
    n="$(jq -r .id <<<"$c")"
    jq '.smart_json' <<<"$c" >"$OUT/xray-$n-smart.json"
    jq '.full_json' <<<"$c" >"$OUT/xray-$n-full.json"
    # Xray prints the reason to stdout, so it must reach the step log.
    "$XRAY_BIN" run -test -c "$OUT/xray-$n-smart.json" || fail client_config_rejected "Xray rejected the generated client config (see the step log)."
    jq -r '[.vless, .hysteria2] | map(select(. != "")) | join("\n")' <<<"$c" >"$OUT/links-$n.txt"
    qrencode -s 8 -m 2 -o "$OUT/qr-$n.png" "$(jq -r .vless <<<"$c")"
  done < <(jq -c '.clients[] | select(.active)' <<<"$listing")
  jq '.server + {clients: .clients, verify: []}' <<<"$listing" >"$OUT/summary.json"
  chown -R --reference="$WORKDIR" "$OUT"
  note links_ready "Client configs created for: $(jq -r '[.clients[].name] | join(", ")' <<<"$listing")" \
    names="$(jq -r '[.clients[].name] | join(", ")' <<<"$listing")"
}

# Settings kitsune-clients.sh needs to build client configs.
write_server_env() {
  local kv
  for kv in "SERVER_IP=$SERVER_IP" "DOMAIN=$DOMAIN" "SNI=$SNI" "XRAY_PORT=$XRAY_PORT" "PUBLIC_KEY=$PUBLIC_KEY" \
            "SHORT_ID=$SHORT_ID" "XHTTP_PATH=$XHTTP_PATH" "ENABLE_HY=$ENABLE_HY" "HY_PORT=$HY_PORT" \
            "HY_SNI=${HY_SNI:-}" "HY_INSECURE=${HY_INSECURE:-1}" "HY_PIN=${HY_PIN:-}" "HY_OBFS=$HY_OBFS" \
            "HY_OBFS_PASS=${HY_OBFS_PASS:-}" "ADBLOCK=$ADBLOCK" "SUB_TOKEN=${SUB_TOKEN:-}"; do
    printf '%s=%q\n' "${kv%%=*}" "${kv#*=}"
  done | (umask 077; cat >"$SERVER_ENV.tmp")
  mv "$SERVER_ENV.tmp" "$SERVER_ENV"
}

# DoH lookup via Cloudflare (to compare with the hosting provider's resolver)
doh_a() { curl -s --max-time 8 -H 'accept: application/dns-json' "https://1.1.1.1/dns-query?name=$1&type=A" \
  | jq -r '[.Answer[]? | select(.type==1) | .data] | first // empty' 2>/dev/null || true; }

# add_verify <ok|warn|fail> <code> <english text> [key=value ...]
add_verify() {
  local status="$1" code="$2" text="$3" f="$WORKDIR/out/summary.json" a="{}" kv; shift 3
  for kv in "$@"; do a="$(jq -c --arg k "${kv%%=*}" --arg v "${kv#*=}" '. + {($k): $v}' <<<"$a")"; done
  [[ -f "$f" ]] && jq --arg s "$status" --arg c "$code" --arg t "$text" --argjson a "$a" \
    '.verify += [{status:$s,code:$c,text:$t,args:$a}]' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
  case "$status" in ok) note "$code" "[OK] $text" "$@" ;; *) warnn "$code" "$text" "$@" ;; esac
}

# Rewrites the VLESS outbound of config $1 for Xray before 25.9.10, which only reads "vnext".
nested_outbound() {
  jq '(.outbounds[] | select(.protocol == "vless") | .settings) |=
    {vnext: [{address, port, users: [{id, encryption}]}]}' "$1" >"$1.nested" && mv "$1.nested" "$1"
}

step_verify() {
  local bad=0 code pid cfg first uuid0 id0 pass0
  first="$(active_clients | jq -c '.[0] // empty')"
  [[ -n "$first" ]] || { add_verify warn no_clients "No active clients, so the tunnels were not tested"; return 0; }
  uuid0="$(jq -r .uuid <<<"$first")"; id0="$(jq -r .id <<<"$first")"; pass0="$(jq -r .hy_pass <<<"$first")"
  jq '.verify = []' "$WORKDIR/out/summary.json" >"$WORKDIR/out/summary.tmp" && mv "$WORKDIR/out/summary.tmp" "$WORKDIR/out/summary.json"

  if systemctl is-active --quiet xray; then add_verify ok svc_xray "Xray service is running"
  else add_verify fail svc_xray_down "Xray service is not running"; bad=1; fi

  # Behind NAT the public address is not on this machine and may not loop back to it.
  local target="$SERVER_IP"
  grep -qF " $SERVER_IP/" <<<"$(ip -o addr show)" || target=127.0.0.1

  # 1) Real VLESS + XHTTP + REALITY tunnel through a temporary Xray client on the server
  cfg="$(mktemp --suffix=.json)"
  jq -n --arg ip "$target" --argjson port "$XRAY_PORT" --arg id "$uuid0" --arg sni "$SNI" \
        --arg pbk "$PUBLIC_KEY" --arg sid "$SHORT_ID" --arg path "$XHTTP_PATH" '
  { log:{loglevel:"warning"},
    inbounds:[{listen:"127.0.0.1",port:10808,protocol:"socks",settings:{udp:false}}],
    outbounds:[{protocol:"vless",settings:{address:$ip,port:$port,id:$id,encryption:"none"},
      streamSettings:{network:"xhttp",xhttpSettings:{path:$path,mode:"auto"},security:"reality",
        realitySettings:{serverName:$sni,fingerprint:"chrome",publicKey:$pbk,password:$pbk,shortId:$sid}}}]}' >"$cfg"
  "$XRAY_BIN" run -test -c "$cfg" >/dev/null 2>&1 || nested_outbound "$cfg"
  "$XRAY_BIN" run -c "$cfg" & pid=$!
  sleep 2
  code="$(curl -s -o /dev/null --max-time 15 -w '%{http_code} %{time_total}' -x socks5h://127.0.0.1:10808 https://www.google.com/generate_204 || true)"
  local tunnel_ok=0
  local secs; secs="$(printf '%.2f' "${code#* }" 2>/dev/null || echo "${code#* }")"
  if [[ "${code%% *}" == 204 ]]; then tunnel_ok=1; add_verify ok tunnel_xhttp "VLESS + XHTTP + REALITY tunnel works (${secs}s)" seconds="$secs"
  else add_verify fail tunnel_xhttp_failed "VLESS + XHTTP + REALITY tunnel test failed (response: ${code:-none})" response="${code:-}"; bad=1; fi

  # User sites: names are resolved on the server over DoH (socks5h), just like on the phone
  local site host sys doh hc
  for site in "${TEST_LIST[@]}"; do
    host="${site#*://}"; host="${host%%/*}"; [[ -n "$host" ]] || continue
    sys="$(getent ahostsv4 "$host" | awk '{print $1; exit}' || true)"
    doh="$(doh_a "$host")"
    if [[ -n "$doh" && -z "$sys" ]]; then
      add_verify warn site_dns_hijack "The hosting resolver does not know $host (NXDOMAIN) but DoH does; the server correctly uses DoH" host="$host"
    fi
    if (( tunnel_ok )); then
      hc="$(curl -s -o /dev/null --max-time 20 -L --max-redirs 3 -w '%{http_code}' -x socks5h://127.0.0.1:10808 "https://$host/" || true)"
      if [[ "$hc" =~ ^[1-5][0-9][0-9]$ ]]; then add_verify ok site_ok "$host opens through the VPN (HTTP $hc, IP via DoH: ${doh:-?})" host="$host" http="$hc" ip="${doh:-}"
      elif [[ -z "$doh" ]]; then add_verify warn site_nxdomain "$host does not exist even in public DNS; check the spelling" host="$host"
      else add_verify warn site_unreachable "$host did not respond through the VPN (code ${hc:-none}); the site may block hosting IPs" host="$host" http="${hc:-}"; fi
    fi
  done
  if [[ "$ADBLOCK" == 1 && "$tunnel_ok" == 1 ]]; then
    hc="$(curl -s -o /dev/null --max-time 8 -w '%{http_code}' -x socks5h://127.0.0.1:10808 https://googleads.g.doubleclick.net/ || true)"
    if [[ "$hc" == 000 ]]; then add_verify ok adblock "Ads are blocked: ad domains do not open through the VPN"
    else add_verify warn adblock_failed "Ad blocking did not work (ad server response: $hc)" http="$hc"; fi
  fi
  kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; rm -f "$cfg"

  # 2) Camouflage: a browser without the key must see a regular website
  if curl -s -o /dev/null --max-time 10 --resolve "$SNI:$XRAY_PORT:127.0.0.1" "https://$SNI:$XRAY_PORT/"; then
    add_verify ok masquerade "Camouflage works: without the key, port ${XRAY_PORT}/tcp serves the real site $SNI" sni="$SNI" port="$XRAY_PORT"
  else add_verify warn masquerade_failed "Camouflage: $SNI did not open on port ${XRAY_PORT}/tcp" sni="$SNI" port="$XRAY_PORT"; fi

  # 3) Hysteria2
  if [[ "$ENABLE_HY" == 1 ]]; then
    if systemctl is-active --quiet hysteria-server; then
      cfg="$(mktemp --suffix=.yaml)"
      {
        echo "server: $target:$HY_PORT"; echo "auth: $id0:$pass0"
        echo "tls:"; echo "  sni: $HY_SNI"; echo "  insecure: $([[ "$HY_INSECURE" == 1 ]] && echo true || echo false)"
        [[ "$HY_OBFS" == 1 ]] && { echo "obfs:"; echo "  type: salamander"; echo "  salamander:"; echo "    password: $HY_OBFS_PASS"; }
        echo "socks5:"; echo "  listen: 127.0.0.1:10809"
      } >"$cfg"
      hysteria client -c "$cfg" & pid=$!
      sleep 3
      code="$(curl -s -o /dev/null --max-time 15 -w '%{http_code} %{time_total}' -x socks5h://127.0.0.1:10809 https://www.google.com/generate_204 || true)"
      kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; rm -f "$cfg"
      if [[ "${code%% *}" == 204 ]]; then add_verify ok tunnel_hy2 "Hysteria2 tunnel works (${code#* }s)" seconds="${code#* }"
      else add_verify warn tunnel_hy2_failed "Hysteria2 tunnel test failed (response: ${code:-none})" response="${code:-}"; fi
    else add_verify warn svc_hy2_down "hysteria-server is not running"; fi
  fi

  if [[ -n "$DOMAIN" ]]; then
    if certbot certificates 2>/dev/null | grep "Domains: $DOMAIN" >/dev/null; then add_verify ok cert "Certificate for $DOMAIN is valid, auto-renewal configured" domain="$DOMAIN"
    else add_verify warn cert_missing "Certificate for $DOMAIN not found" domain="$DOMAIN"; fi
  fi
  if [[ "$ENABLE_FW" == 1 ]]; then
    if ufw status | grep "Status: active" >/dev/null; then add_verify ok firewall "Firewall is active"
    else add_verify warn firewall_off "Firewall is not active"; fi
  fi
  chown -R --reference="$WORKDIR" "$WORKDIR/out"
  (( bad == 0 )) || fail tunnel_failed "The main tunnel did not pass the check. Open the step log or retry."
}

# ============================================================ main
load_state
trap resume_auto_updates EXIT
trap 'exit 143' TERM INT HUP
STEPS=(
  "Checking the server|step_preflight|0"
  "Installing system packages|step_packages|0"
  "Network: IP, DNS, TCP BBR|step_network|0"
  "Installing Xray-core|step_xray_install|0"
  "Keys, clients and camouflage|step_secrets|0"
)
[[ -n "$DOMAIN" ]]       && STEPS+=("Camouflage site and Let's Encrypt certificate|step_site|0")
STEPS+=("Configuring and starting Xray|step_xray_config|0")
[[ "$ENABLE_HY" == 1 ]]  && STEPS+=("Installing and starting Hysteria2|step_hysteria|1")
[[ "$ENABLE_FW" == 1 ]]  && STEPS+=("Firewall (UFW)|step_firewall|1")
STEPS+=("Hardening (fail2ban, auto-updates, SSH)|step_hardening|1"
        "Generating links, subscriptions and QR codes|step_links|0"
        "Verification: real tunnel tests|step_verify|1")
TOTAL=${#STEPS[@]}
init_progress

echo "${DIM}Detailed log on the server: $LOG${R0}"
for s in "${STEPS[@]}"; do
  IFS='|' read -r title fn skip <<<"$s"
  run_step "$title" "$fn" "$skip"
done
chown -R --reference="$WORKDIR" "$WORKDIR/out" 2>/dev/null || true
rm -f "$NOTES" "$NOTES_TXT" "$PROGRESS"
echo
echo "${GR}${B}Server is ready.${R0}"
if [[ "$EVENTS" == 1 && -f "$WORKDIR/out/summary.json" ]]; then
  printf '@@KITSUNE {"e":"result","summary":%s}\n' "$(jq -c . "$WORKDIR/out/summary.json")"
fi
ev '{"e":"done"}'
exit 0
