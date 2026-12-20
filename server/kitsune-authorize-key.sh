#!/bin/sh
# Adds a public key to the authorized_keys file sshd actually reads and fixes the
# permissions that make sshd silently ignore keys (StrictModes).
# Usage: sh kitsune-authorize-key.sh 'ssh-ed25519 AAAA... kitsune@android'
set -u
umask 077

PUB="${1:?usage: kitsune-authorize-key.sh '<authorized_keys line>'}"
USER_NAME=$(id -un)
HOME_DIR=$(getent passwd "$USER_NAME" | cut -d: -f6)
[ -n "$HOME_DIR" ] || HOME_DIR=$HOME
SSHD=$(command -v sshd || echo /usr/sbin/sshd)

CONF=""

# Reloads sshd and waits until it accepts connections again, so the app's next sign-in
# does not hit the moment sshd re-executes itself.
reload_sshd() {
  systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null || service ssh reload 2>/dev/null \
    || { [ -s /run/sshd.pid ] && kill -HUP "$(cat /run/sshd.pid)"; }
  sleep 1
  port=$(printf '%s\n' "$CONF" | awk '$1=="port"{print $2; exit}')
  tries=0
  while [ "$tries" -lt 20 ] && ! ss -Hltn "sport = :${port:-22}" 2>/dev/null | grep -q .; do
    sleep 0.5
    tries=$((tries + 1))
  done
}
[ "$(id -u)" = 0 ] && CONF=$($SSHD -T 2>/dev/null)

FILE=$(printf '%s\n' "$CONF" | awk '$1=="authorizedkeysfile"{print $2; exit}')
if [ -z "$FILE" ] || [ "$FILE" = none ]; then FILE=.ssh/authorized_keys; fi
FILE=$(printf '%s' "$FILE" | sed "s|%h|$HOME_DIR|g; s|%u|$USER_NAME|g; s|%%|%|g")
case $FILE in /*) ;; *) FILE="$HOME_DIR/$FILE" ;; esac

mkdir -p "$(dirname "$FILE")"
touch "$FILE"
grep -qxF "$PUB" "$FILE" || printf '%s\n' "$PUB" >>"$FILE"
chmod 600 "$FILE"
chmod go-w "$HOME_DIR"
[ -d "$HOME_DIR/.ssh" ] && chmod 700 "$HOME_DIR/.ssh"
command -v restorecon >/dev/null 2>&1 && restorecon -R "$HOME_DIR/.ssh" 2>/dev/null

if [ "$(id -u)" = 0 ] && printf '%s\n' "$CONF" | grep -qi '^pubkeyauthentication no'; then
  if grep -qiE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config; then
    printf 'PubkeyAuthentication yes\n' >/etc/ssh/sshd_config.d/00-kitsune-pubkey.conf
  else
    sed -i -E 's/^[[:space:]]*PubkeyAuthentication[[:space:]]+no/PubkeyAuthentication yes/I' /etc/ssh/sshd_config
  fi
  if $SSHD -t; then
    reload_sshd
  fi
fi
# OpenSSH 9.8+ refuses an address after a few aborted sign-ins, which a reconnecting phone
# triggers easily; the installer's fail2ban guards SSH instead.
if [ "$(id -u)" = 0 ] && printf '%s\n' "$CONF" | grep -q '^persourcepenalties ' \
  && ! printf '%s\n' "$CONF" | grep -qx 'persourcepenalties no' \
  && grep -qiE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config; then
  printf 'PerSourcePenalties no\n' >/etc/ssh/sshd_config.d/00-kitsune-penalties.conf
  if $SSHD -t 2>/dev/null; then
    reload_sshd
  else
    rm -f /etc/ssh/sshd_config.d/00-kitsune-penalties.conf
  fi
fi
exit 0
