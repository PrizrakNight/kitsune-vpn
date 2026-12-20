#!/usr/bin/env bash
# Kitsune VPS security audit and fixes. All output is JSON (see PROTOCOL.md).
#
#   kitsune-security.sh audit          score and list of checks; with STREAM=1 each check is also printed as found
#   kitsune-security.sh apply <id>     apply a fix; risky fixes arm an automatic rollback in 90 s
#   kitsune-security.sh start <id>     run "apply" in the background, so a dropped SSH session cannot stop it
#   kitsune-security.sh status <id>    state and result of a fix run with "start"
#   kitsune-security.sh confirm <id>   the client still has access: cancel the pending rollback
#   kitsune-security.sh undo <id>      roll a fix back manually
#
# TRUSTED_KEYS: space-separated base64 bodies of public keys used by the app; they are never touched.
set -uo pipefail
export LC_ALL=C DEBIAN_FRONTEND=noninteractive

CMD="${1:-audit}"; ID="${2:-}"
STATE=/var/lib/kitsune
ROLLBACK_SEC="${ROLLBACK_SEC:-90}"
: "${TRUSTED_KEYS:=}" "${STREAM:=0}"
mkdir -p "$STATE/backup"; chmod 700 "$STATE"

[[ $EUID -eq 0 ]] || { echo '{"ok":false,"code":"not_root","error":"Root privileges are required"}'; exit 1; }

# ---------------------------------------------------------------- JSON
jstr() { local s="$1"; s="${s//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//$'\t'/ }"; s="${s//$'\r'/}"; s="${s//$'\n'/\\n}"
         printf '"%s"' "$(printf '%s' "$s" | tr -d '\000-\010\013\014\016-\037')"; }
CHECKS=()
kv_json() { local a="" kv; for kv in "$@"; do a+="${a:+,}$(jstr "${kv%%=*}"):$(jstr "${kv#*=}")"; done; printf '{%s}' "$a"; }
# add <id> <ok|issue> <high|mid|low|-> <area> <fixable 0|1> <risky 0|1> <english title> <english detail> [key=value ...]
# The app localizes by id + status + args; title/detail are the English fallback.
add() {
  local id="$1" st="$2" sev="$3" area="$4" fx="$5" rk="$6" title="$7" detail="$8"; shift 8
  local check
  check="{\"id\":$(jstr "$id"),\"status\":$(jstr "$st"),\"severity\":$(jstr "$sev"),\"area\":$(jstr "$area"),\"fixable\":$([[ "$fx" == 1 ]] && echo true || echo false),\"risky\":$([[ "$rk" == 1 ]] && echo true || echo false),\"title\":$(jstr "$title"),\"detail\":$(jstr "$detail"),\"args\":$(kv_json "$@")}"
  CHECKS+=("$check")
  [[ "$STREAM" == 1 ]] && printf '{"check":%s}\n' "$check"
  return 0
}
# out_ok <code> <english message> [needs_confirm] [rollback_in] [key=value ...]
out_ok() {
  local code="$1" m="$2" nc="${3:-false}" rb="${4:-0}"; shift; shift; (( $# )) && shift; (( $# )) && shift
  printf '{"ok":true,"id":%s,"code":%s,"message":%s,"needs_confirm":%s,"rollback_in":%s,"args":%s}\n' "$(jstr "$ID")" "$(jstr "$code")" "$(jstr "$m")" "$nc" "$rb" "$(kv_json "$@")"
}
out_fail() { printf '{"ok":false,"id":%s,"code":%s,"error":%s}\n' "$(jstr "$ID")" "$(jstr "$1")" "$(jstr "$2")"; exit 1; }

JOBS="$STATE/jobs"
# The last meaningful line a running fix wrote to its log, such as the package being set up.
job_progress() {
  tail -c 2000 "$JOBS/$ID.log" 2>/dev/null | tr '\r' '\n' | sed 's/\x1b\[[0-9;]*[A-Za-z]//g' \
    | grep -av -e '^[[:space:]]*$' -e '^debconf' | tail -n1 | cut -c1-120
}
job_running() { local p; p="$(cat "$JOBS/$ID.pid" 2>/dev/null)" && [[ -n "$p" && -d "/proc/$p" ]]; }

# ---------------------------------------------------------------- facts
SSHD=$(command -v sshd || echo /usr/sbin/sshd)
SSHCONF="$($SSHD -T 2>/dev/null || true)"
sshv() { awk -v k="$1" '$1==k{print $2; exit}' <<<"$SSHCONF"; }
SSH_PORT="$(sshv port)"; SSH_PORT="${SSH_PORT:-22}"
HOME_DIR="$(getent passwd root | cut -d: -f6)"; HOME_DIR="${HOME_DIR:-/root}"
AK="$HOME_DIR/.ssh/authorized_keys"
have() { command -v "$1" >/dev/null 2>&1; }
ufw_active() { have ufw && grep -q '^Status: active' <<<"$(ufw status 2>/dev/null)"; }
hy_active() { systemctl is-active --quiet hysteria-server 2>/dev/null; }
nginx_active() { systemctl is-active --quiet nginx 2>/dev/null; }
reload_ssh() { systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || service ssh reload 2>/dev/null || true; }

# Foreign keys: authorized_keys entries not created by Kitsune and not trusted by the app
SECRET_FILES=(/usr/local/etc/xray/config.json /etc/hysteria/config.yaml /etc/hysteria/key.pem /etc/kitsune/state.env
              /etc/kitsune/clients.json /etc/kitsune/server.env)
# Secret files that other local users can read.
readable_secrets() {
  local f; for f in "${SECRET_FILES[@]}"; do
    [[ -e "$f" ]] && (( 8#$(stat -c %a "$f") & 8#007 )) && printf '%s\n' "$f"
  done; return 0
}
service_group() {
  local g u
  g="$(systemctl show -p Group --value "$1" 2>/dev/null)"; [[ -n "$g" ]] && { echo "$g"; return; }
  u="$(systemctl show -p User --value "$1" 2>/dev/null)"; id -gn "${u:-root}" 2>/dev/null || echo root
}
# Latest release tag of GitHub repository $1, read from the release page redirect: the
# GitHub API allows 60 anonymous requests an hour per address, which shared IPs run out of.
latest_release() {
  local url
  url="$(curl -fsSIL -o /dev/null -w '%{url_effective}' --max-time 8 "https://github.com/$1/releases/latest" 2>/dev/null)" || return 0
  [[ "$url" == */releases/tag/* ]] && printf '%s\n' "${url##*/releases/tag/}"
}

# version_older <current> <latest>: true when current is lower than latest.
version_older() { [[ "$1" != "$2" && "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" == "$1" ]]; }

foreign_keys() {
  [[ -f "$AK" ]] || return 0
  local line body
  while IFS= read -r line; do
    [[ -z "${line// }" || "$line" == \#* ]] && continue
    read -r _ body _ <<<"$(sed -E 's/^(.* )?(ssh-|ecdsa-|sk-)/\2/' <<<"$line")"
    [[ -n "$body" && " $TRUSTED_KEYS " == *" $body "* ]] && continue
    printf '%s\n' "$line"
  done <"$AK"
}

# Publicly listening ports outside the allowed set that the firewall does not block
extra_ports() {
  local allowed=" $SSH_PORT 443 " line proto addr port proc
  nginx_active && allowed+="80 "
  while read -r proto _ _ addr _ proc; do
    port="${addr##*:}"; addr="${addr%:*}"
    [[ "$addr" == 127.* || "$addr" == "[::1]" || "$addr" == "::1" || "$addr" == "127.0.0.53%lo" ]] && continue
    [[ "$port" =~ ^[0-9]+$ ]] || continue
    [[ "$allowed" == *" $port "* ]] && continue
    [[ "$proc" =~ \"([^\"]+)\" ]] && proc="${BASH_REMATCH[1]}" || proc="?"
    [[ "$proc" == systemd-resolve || "$proc" == chronyd || "$proc" == dhclient || "$proc" == systemd-network ]] && continue
    if ufw_active && ! grep -Eq "^${port}(/(tcp|udp))?[[:space:]]+ALLOW" <<<"$(ufw status 2>/dev/null)"; then continue; fi
    printf '%s/%s %s\n' "$port" "$proto" "$proc"
  done < <(ss -H -tulpn 2>/dev/null) | sort -u
}

# ---------------------------------------------------------------- audit
audit() {
  # SSH: password login
  if [[ "$(sshv passwordauthentication)" == yes ]]; then
    add ssh_password issue high ssh 1 1 "SSH password login is enabled" "Bots try passwords around the clock. You already log in with a key, so passwords can be disabled."
  else add ssh_password ok - ssh 0 0 "Key-only SSH login" ""; fi

  # SSH: foreign keys
  local fk n names
  fk="$(foreign_keys)"
  if [[ -n "$fk" ]]; then
    n=$(grep -c . <<<"$fk")
    names="$(awk '{c=""; for(i=3;i<=NF;i++) c=c (c?" ":"") $i; print (c? c : "(no comment)")}' <<<"$fk" | paste -sd ',' | sed 's/,/, /g')"
    add foreign_keys issue high ssh 1 1 "Foreign SSH keys: $n" "authorized_keys contains keys not created by Kitsune: $names. If you did not add them, they allow logging in behind your back." count="$n" keys="$names"
  else add foreign_keys ok - ssh 0 0 "No foreign SSH keys" ""; fi

  # Firewall
  if ufw_active; then add firewall ok - network 0 0 "Firewall is active" ""
  else add firewall issue high network 1 1 "Firewall is off" "Every service on the server is reachable from the internet. UFW will be enabled with only SSH and VPN open." ssh_port="$SSH_PORT"; fi

  # Extra open ports
  local ep ports list
  ep="$(extra_ports)"
  if [[ -n "$ep" ]]; then
    ports="$(awk '{print $1}' <<<"$ep" | paste -sd ',' | sed 's/,/, /g')"
    list="$(awk '{print $1" ("$2")"}' <<<"$ep" | paste -sd ',' | sed 's/,/, /g')"
    add open_ports issue mid network 1 1 "Open ports: $ports" "These services are reachable from the internet: $list. They will be closed in the firewall and keep working locally." ports="$ports" services="$list"
  else add open_ports ok - network 0 0 "No unexpected open ports" ""; fi

  # fail2ban
  if systemctl is-active --quiet fail2ban 2>/dev/null; then add fail2ban ok - ssh 0 0 "fail2ban is running" ""
  else add fail2ban issue mid ssh 1 0 "No brute-force protection" "fail2ban is not running, so nothing bans IPs that guess SSH credentials."; fi

  # Automatic updates
  if dpkg -s unattended-upgrades >/dev/null 2>&1 && grep -qs 'Unattended-Upgrade "1"' /etc/apt/apt.conf.d/20auto-upgrades; then
    add auto_updates ok - updates 0 0 "Automatic security updates" ""
  else add auto_updates issue mid updates 1 0 "Automatic updates are off" "Vulnerability fixes are not installed automatically. Automatic security updates will be enabled."; fi

  # Pending updates
  local up sec
  up=$(apt-get -s -o Debug::NoLocking=1 upgrade 2>/dev/null | grep -c '^Inst' || true)
  sec=$(apt-get -s -o Debug::NoLocking=1 upgrade 2>/dev/null | grep '^Inst' | grep -ci security || true)
  if (( up > 0 )); then
    add pending_updates issue "$([[ $sec -gt 0 ]] && echo mid || echo low)" updates 1 0 "Updates available: $up" "Security updates among them: $sec. Installing takes a couple of minutes." count="$up" security="$sec"
  else add pending_updates ok - updates 0 0 "System is up to date" ""; fi

  # Reboot
  if [[ -f /var/run/reboot-required ]]; then
    add reboot_required issue low updates 1 0 "Reboot required" "The kernel or system libraries were updated; the fixes take effect after a reboot. The VPN will be down for about a minute."
  else add reboot_required ok - updates 0 0 "No reboot required" ""; fi

  # Journal retention
  local ret; ret="$(systemd-analyze cat-config systemd/journald.conf 2>/dev/null | grep -E '^[[:space:]]*MaxRetentionSec=' | tail -n1 | cut -d= -f2)"
  if [[ -n "$ret" && "$ret" != 0 ]]; then add journald ok - privacy 0 0 "Logs are kept for a limited time ($ret)" "" retention="$ret"
  else add journald issue mid privacy 1 0 "Logs are kept indefinitely" "The system remembers who logged in and connected, and when. Retention will be limited to one day."; fi

  # Xray access log
  if [[ -f /usr/local/etc/xray/config.json ]] && have jq; then
    if [[ "$(jq -r '.log.access // ""' /usr/local/etc/xray/config.json 2>/dev/null)" == none ]]; then
      add xray_logs ok - privacy 0 0 "Xray access log is off" ""
    else add xray_logs issue mid privacy 1 0 "Xray logs visited sites" "Addresses of the sites you open through the VPN end up in the Xray log. It will be disabled."; fi
  fi

  # Secrets readable by other users
  local loose; loose="$(readable_secrets | paste -sd ',' | sed 's/,/, /g')"
  if [[ -n "$loose" ]]; then
    add secret_files issue mid system 1 0 "Secret files are readable by everyone" "Any local user or compromised service can read VPN keys from: $loose. Access will be limited to root and the VPN services." files="$loose"
  else add secret_files ok - system 0 0 "VPN keys are protected" ""; fi

  # VPN software versions
  if have curl && have jq; then
    local cur latest old=()
    if [[ -x /usr/local/bin/xray ]]; then
      cur="$(/usr/local/bin/xray version 2>/dev/null | awk 'NR==1{print $2}')"; latest="$(latest_release XTLS/Xray-core)"; latest="${latest#v}"
      [[ -n "$cur" && -n "$latest" ]] && version_older "$cur" "$latest" && old+=("Xray $cur -> $latest")
    fi
    if have hysteria; then
      cur="$(hysteria version 2>/dev/null | awk '/^Version:/{print $2}')"; cur="${cur#v}"; latest="$(latest_release apernet/hysteria)"; latest="${latest#app/v}"
      [[ -n "$cur" && -n "$latest" ]] && version_older "$cur" "$latest" && old+=("Hysteria2 $cur -> $latest")
    fi
    if (( ${#old[@]} )); then
      local list; list="$(printf '%s\n' "${old[@]}" | paste -sd ',' | sed 's/,/, /g')"
      add vpn_updates issue mid updates 0 0 "VPN software is outdated" "New versions: $list. Use Reinstall in the app: keys and client links stay the same." versions="$list"
    else add vpn_updates ok - updates 0 0 "VPN software is up to date" ""; fi
  fi

  # Rule lists used for ad blocking
  if [[ -f /usr/local/share/xray/geosite.dat ]]; then
    local age=$(( ($(date +%s) - $(stat -c %Y /usr/local/share/xray/geosite.dat)) / 86400 ))
    if (( age > 7 )) && [[ -x /usr/local/lib/kitsune/update-geodata.sh ]]; then
      add geodata issue low updates 1 0 "Ad and routing lists are $age days old" "New ad domains are not blocked until the lists are refreshed." days="$age"
    elif (( age > 7 )); then
      add geodata issue low updates 0 0 "Ad and routing lists are $age days old" "Use Reinstall in the app to turn on daily updates." days="$age"
    else add geodata ok - updates 0 0 "Ad and routing lists are fresh" ""; fi
  fi

  # Hosting agent
  if systemctl is-active --quiet qemu-guest-agent 2>/dev/null; then
    add hoster_agent issue low privacy 1 0 "Hosting provider agent is running" "qemu-guest-agent lets the hosting provider run commands on the server. Disabling it may break password reset and snapshots in the provider's panel."
  else add hoster_agent ok - privacy 0 0 "No hosting provider agent" ""; fi

  # Time sync
  if [[ "$(timedatectl show -p NTPSynchronized --value 2>/dev/null)" == yes ]]; then add time_sync ok - system 0 0 "Clock is synchronized" ""
  else add time_sync issue low system 1 0 "Clock is not synchronized" "REALITY is sensitive to clock drift: the VPN may fail to connect if the time is off."; fi

  # Advice without an automatic fix
  [[ "$SSH_PORT" == 22 ]] && add ssh_port issue low ssh 0 0 "SSH runs on the default port 22" "Changing the port is not protection by itself, but it removes scanner noise from the logs. Change it manually." port="$SSH_PORT"
  local su; su="$(getent group sudo | cut -d: -f4)"
  [[ -n "$su" ]] && add sudo_users issue low system 0 0 "Users with sudo rights: $su" "Make sure you know each of them. Kitsune never removes users automatically." users="$su"

  # Score
  local score=100 c
  for c in "${CHECKS[@]}"; do
    [[ "$c" == *'"status":"issue"'* ]] || continue
    case "$c" in *'"severity":"high"'*) score=$((score-15));; *'"severity":"mid"'*) score=$((score-8));; *) score=$((score-3));; esac
  done
  (( score < 0 )) && score=0
  printf '{"ok":true,"score":%d,"ssh_port":%s,"hostname":%s,"checks":[%s]}\n' "$score" "$SSH_PORT" "$(jstr "$(hostname)")" "$(IFS=,; echo "${CHECKS[*]}")"
}

# ---------------------------------------------------------------- fixes
RB=""   # rollback script of the current fix
begin_fix() { RB="$STATE/rollback-$ID.sh"; mkdir -p "$STATE/backup/$ID"; printf '#!/bin/bash\n# rollback of %s\n' "$ID" >"$RB"; chmod 700 "$RB"; }
rb() { printf '%s\n' "$*" >>"$RB"; }
end_rb() { printf 'rm -f %q %q\n' "$STATE/pending-$ID" "$RB" >>"$RB"; }

arm_rollback() {  # automatic rollback unless the app confirms it still has access
  touch "$STATE/pending-$ID"
  systemctl stop "kitsune-rb-$ID.timer" "kitsune-rb-$ID.service" >/dev/null 2>&1 || true
  systemctl reset-failed "kitsune-rb-$ID.timer" "kitsune-rb-$ID.service" >/dev/null 2>&1 || true
  if have systemd-run && systemd-run --quiet --unit="kitsune-rb-$ID" --on-active="$ROLLBACK_SEC" /bin/bash -c "[ -f '$STATE/pending-$ID' ] && /bin/bash '$RB'" >/dev/null 2>&1; then
    return 0
  fi
  nohup setsid /bin/bash -c "sleep $ROLLBACK_SEC; [ -f '$STATE/pending-$ID' ] && /bin/bash '$RB'" >/dev/null 2>&1 &
}

fix_ssh_password() {
  local f=/etc/ssh/sshd_config.d/00-kitsune-password.conf
  grep -qiE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config || out_fail no_sshd_include "sshd_config has no Include for sshd_config.d; change it manually."
  rb "rm -f $f"; rb "systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || true"; end_rb
  printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin prohibit-password\n' >"$f"
  $SSHD -t 2>/dev/null || { rm -f "$f"; out_fail sshd_rejected "sshd rejected the setting; nothing was changed."; }
  arm_rollback; reload_ssh
  out_ok ssh_password_off "Password login disabled. Checking that key login still works..." true "$ROLLBACK_SEC"
}

fix_foreign_keys() {
  [[ -f "$AK" ]] || out_fail no_authorized_keys "authorized_keys was not found."
  local fk; fk="$(foreign_keys)"; [[ -n "$fk" ]] || { end_rb; out_ok already_ok "No foreign keys left."; return; }
  cp -p "$AK" "$STATE/backup/$ID/authorized_keys"
  rb "cp -p '$STATE/backup/$ID/authorized_keys' '$AK'"; end_rb
  local tmp; tmp="$(mktemp)"
  grep -vxF -f <(printf '%s\n' "$fk") "$AK" >"$tmp" || true
  [[ -s "$tmp" ]] || { rm -f "$tmp"; out_fail would_lock_out "No keys would remain after removal; cancelled to keep your access."; }
  arm_rollback
  cat "$tmp" >"$AK"; rm -f "$tmp"
  out_ok keys_removed "Removed keys: $(grep -c . <<<"$fk"). A backup copy was saved." true "$ROLLBACK_SEC" count="$(grep -c . <<<"$fk")"
}

fw_base() {  # enable UFW keeping SSH and VPN open
  have ufw || apt-get -o DPkg::Lock::Timeout=600 install -y -qq ufw >/dev/null 2>&1 || out_fail install_failed "Failed to install ufw." 
  ufw allow "$SSH_PORT/tcp" >/dev/null
  ufw allow 443/tcp >/dev/null
  hy_active && ufw allow 443/udp >/dev/null
  nginx_active && ufw allow 80/tcp >/dev/null
  ufw --force enable >/dev/null
}
fix_firewall() {
  ufw_active && { end_rb; out_ok already_ok "The firewall is already on."; return; }
  rb "ufw --force disable"; end_rb
  arm_rollback; fw_base
  out_ok firewall_on "Firewall enabled: SSH ($SSH_PORT) and VPN (443) are open." true "$ROLLBACK_SEC" ssh_port="$SSH_PORT"
}
fix_open_ports() {
  local ep p; ep="$(extra_ports)"; [[ -n "$ep" ]] || { end_rb; out_ok already_ok "No unexpected ports left."; return; }
  if ! ufw_active; then rb "ufw --force disable"; fi
  while read -r p _; do rb "ufw --force delete deny $p >/dev/null 2>&1 || true"; done <<<"$ep"
  end_rb; arm_rollback
  ufw_active || fw_base
  while read -r p _; do ufw deny "$p" >/dev/null; done <<<"$ep"
  out_ok ports_closed "Closed in the firewall: $(awk '{print $1}' <<<"$ep" | paste -sd ' ')." true "$ROLLBACK_SEC" ports="$(awk '{print $1}' <<<"$ep" | paste -sd ' ')"
}
fix_fail2ban() {
  apt-get -o DPkg::Lock::Timeout=600 install -y -qq fail2ban python3-systemd >/dev/null 2>&1 || out_fail install_failed "Failed to install fail2ban."
  mkdir -p /etc/fail2ban/jail.d
  printf '[DEFAULT]\nignoreip = 127.0.0.1/8 ::1\n\n[sshd]\nenabled = true\nbackend = systemd\nmode = normal\nport = %s\nmaxretry = 8\nfindtime = 10m\nbantime = 30m\n' \
    "$SSH_PORT" >/etc/fail2ban/jail.d/kitsune.local
  rb "systemctl disable --now fail2ban >/dev/null 2>&1 || true"; end_rb
  systemctl enable --quiet fail2ban >/dev/null 2>&1; systemctl restart --no-block fail2ban >/dev/null 2>&1 || out_fail service_failed "fail2ban did not start."
  out_ok fail2ban_on "fail2ban enabled: 8 failed attempts in 10 minutes ban the IP for 30 minutes."
}
fix_auto_updates() {
  apt-get -o DPkg::Lock::Timeout=600 install -y -qq unattended-upgrades >/dev/null 2>&1 || out_fail install_failed "Failed to install unattended-upgrades."
  local f=/etc/apt/apt.conf.d/20auto-upgrades
  [[ -f "$f" ]] && { cp -p "$f" "$STATE/backup/$ID/"; rb "cp -p '$STATE/backup/$ID/20auto-upgrades' '$f'"; } || rb "rm -f '$f'"
  end_rb
  printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' >"$f"
  out_ok auto_updates_on "Security updates will be installed automatically."
}
# Whether a package manager is working right now. unattended-upgrade-shutdown, which idles
# all the time, does not count.
package_manager_busy() {
  pgrep -x apt-get >/dev/null || pgrep -x apt >/dev/null || pgrep -x dpkg >/dev/null \
    || pgrep -f 'apt\.systemd\.daily|/usr/bin/unattended-upgrade( |$)' >/dev/null
}

# Stops the system's own scheduled upgrade, which would otherwise hold the package lock for
# a long time on a fresh server, and waits until the lock is free.
wait_for_package_lock() {
  timeout 30 systemctl stop apt-daily.service apt-daily-upgrade.service >/dev/null 2>&1 || true
  local waited=0
  while package_manager_busy; do
    (( waited % 15 == 0 )) && echo "Waiting for another package manager to finish (${waited} s)" >&2
    (( waited >= 1200 )) && return 1
    sleep 3; waited=$((waited + 3))
  done
}

fix_pending_updates() {
  end_rb
  local apt=(-o DPkg::Lock::Timeout=1200 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
    -o Dpkg::Progress-Fancy=0)
  wait_for_package_lock || out_fail package_lock_busy "Another package manager has been busy for 20 minutes. Try again later."
  dpkg --configure -a --force-confdef --force-confold >&2 || true
  apt-get "${apt[@]}" update -qq >&2
  apt-get "${apt[@]}" -y -f install >&2 || true
  apt-get "${apt[@]}" -y upgrade >&2 || out_fail upgrade_failed "The upgrade failed."
  out_ok updated "Updates installed$([[ -f /var/run/reboot-required ]] && echo '; a reboot is required')." false 0 reboot="$([[ -f /var/run/reboot-required ]] && echo 1 || echo 0)"
}
fix_reboot_required() {
  end_rb
  systemd-run --quiet --on-active=5 /bin/systemctl reboot >/dev/null 2>&1 || nohup setsid /bin/bash -c 'sleep 5; reboot' >/dev/null 2>&1 &
  out_ok rebooting "The server reboots in 5 seconds. The VPN will be back in about a minute."
}
fix_journald() {
  local f=/etc/systemd/journald.conf.d/kitsune.conf
  mkdir -p /etc/systemd/journald.conf.d
  rb "rm -f $f"; rb "systemctl restart systemd-journald"; end_rb
  printf '[Journal]\nMaxRetentionSec=1day\nSystemMaxUse=50M\n' >"$f"
  systemctl restart systemd-journald
  journalctl --vacuum-time=1d >/dev/null 2>&1 || true
  out_ok journald_limited "Logs are kept for one day at most; older entries were removed."
}
fix_xray_logs() {
  local f=/usr/local/etc/xray/config.json
  [[ -f "$f" ]] || out_fail no_xray_config "Xray config was not found."
  cp -p "$f" "$STATE/backup/$ID/config.json"
  rb "cp -p '$STATE/backup/$ID/config.json' '$f'"; rb "systemctl restart xray"; end_rb
  jq '.log = ((.log // {}) + {access: "none", dnsLog: false})' "$f" >"$f.kitsune.json" && /usr/local/bin/xray run -test -c "$f.kitsune.json" >/dev/null 2>&1 \
    || { rm -f "$f.kitsune.json"; out_fail xray_rejected "Xray rejected the modified config; nothing was changed."; }
  chgrp "$(service_group xray)" "$f.kitsune.json"; chmod 640 "$f.kitsune.json"
  mv "$f.kitsune.json" "$f"; systemctl restart xray
  out_ok xray_logs_off "Xray access log disabled."
}
fix_hoster_agent() {
  rb "systemctl unmask qemu-guest-agent >/dev/null 2>&1; systemctl enable --now qemu-guest-agent >/dev/null 2>&1 || true"; end_rb
  systemctl disable --now qemu-guest-agent >/dev/null 2>&1; systemctl mask qemu-guest-agent >/dev/null 2>&1
  out_ok agent_off "Hosting provider agent disabled."
}
fix_time_sync() {
  end_rb
  timedatectl set-ntp true >/dev/null 2>&1 || apt-get -o DPkg::Lock::Timeout=600 install -y -qq systemd-timesyncd >/dev/null 2>&1
  timedatectl set-ntp true >/dev/null 2>&1 || out_fail ntp_failed "Failed to enable time synchronization."
  out_ok ntp_on "Time synchronization enabled."
}

# ---------------------------------------------------------------- main
fix_geodata() {
  end_rb
  /usr/local/lib/kitsune/update-geodata.sh || out_fail geodata_failed "The lists could not be downloaded."
  out_ok geodata_updated "Ad and routing lists updated."
}

fix_secret_files() {
  local f unit loose; loose="$(readable_secrets)"
  [[ -n "$loose" ]] || { end_rb; out_ok already_ok "Secret files are already protected."; return; }
  while IFS= read -r f; do
    rb "chown $(stat -c '%u:%g' "$f") '$f'; chmod $(stat -c %a "$f") '$f'"
  done <<<"$loose"
  rb "systemctl try-restart xray hysteria-server 2>/dev/null || true"; end_rb
  while IFS= read -r f; do
    case "$f" in
      /usr/local/etc/xray/*) chgrp "$(service_group xray)" "$f"; chmod 640 "$f" ;;
      /etc/hysteria/*) chgrp "$(service_group hysteria-server)" "$f"; chmod 640 "$f" ;;
      *) chmod 600 "$f" ;;
    esac
  done <<<"$loose"
  for unit in xray hysteria-server; do
    systemctl is-active --quiet "$unit" || continue
    systemctl restart "$unit"; sleep 2
    systemctl is-active --quiet "$unit" || { bash "$RB"; out_fail service_failed "$unit did not start with the new permissions; they were restored." service="$unit"; }
  done
  out_ok secret_files_protected "Access to VPN keys is limited to root and the VPN services."
}

case "$CMD" in
  audit) audit ;;
  apply)
    [[ "$ID" =~ ^[a-z_]+$ ]] && declare -F "fix_$ID" >/dev/null || out_fail unknown_fix "Unknown fix: $ID"
    begin_fix; "fix_$ID" ;;
  start)
    [[ "$ID" =~ ^[a-z_]+$ ]] && declare -F "fix_$ID" >/dev/null || out_fail unknown_fix "Unknown fix: $ID"
    job_running && out_fail busy "This fix is already running."
    mkdir -p "$JOBS"; chmod 700 "$JOBS"
    install -m 700 "$(readlink -f "${BASH_SOURCE[0]}")" "$JOBS/$ID.sh"
    rm -f "$JOBS/$ID.out" "$JOBS/$ID.log"
    setsid nohup env TRUSTED_KEYS="$TRUSTED_KEYS" ROLLBACK_SEC="$ROLLBACK_SEC" \
      /bin/bash "$JOBS/$ID.sh" apply "$ID" >"$JOBS/$ID.out" 2>"$JOBS/$ID.log" </dev/null &
    echo $! >"$JOBS/$ID.pid"
    printf '{"ok":true,"id":%s,"state":"running"}\n' "$(jstr "$ID")" ;;
  status)
    [[ "$ID" =~ ^[a-z_]+$ ]] || out_fail bad_id "Invalid id"
    if job_running; then
      printf '{"ok":true,"id":%s,"state":"running","progress":%s}\n' "$(jstr "$ID")" "$(jstr "$(job_progress)")"
    elif [[ -s "$JOBS/$ID.out" ]] && result="$(grep '^{' "$JOBS/$ID.out" | tail -n1)" && [[ -n "$result" ]]; then
      printf '{"ok":true,"id":%s,"state":"done","result":%s}\n' "$(jstr "$ID")" "$result"
    else printf '{"ok":true,"id":%s,"state":"unknown"}\n' "$(jstr "$ID")"; fi ;;
  confirm)
    [[ "$ID" =~ ^[a-z_]+$ ]] || out_fail bad_id "Invalid id"
    rm -f "$STATE/pending-$ID"
    systemctl stop "kitsune-rb-$ID.timer" "kitsune-rb-$ID.service" >/dev/null 2>&1 || true
    systemctl reset-failed "kitsune-rb-$ID.timer" "kitsune-rb-$ID.service" >/dev/null 2>&1 || true
    out_ok confirmed "Change confirmed." ;;
  undo)
    [[ "$ID" =~ ^[a-z_]+$ ]] || out_fail bad_id "Invalid id"
    [[ -f "$STATE/rollback-$ID.sh" ]] || out_fail no_rollback "No saved rollback for this fix."
    /bin/bash "$STATE/rollback-$ID.sh" >/dev/null 2>&1 || out_fail rollback_failed "Rollback failed."
    out_ok undone "Change rolled back." ;;
  *) out_fail unknown_command "Unknown command: $CMD" ;;
esac
