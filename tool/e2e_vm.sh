#!/usr/bin/env bash
# Boots a disposable Debian cloud VM for the end-to-end install test and collects its state.
#
# Usage:
#   tool/e2e_vm.sh start <bookworm|trixie>   boot the VM; SSH is forwarded to 127.0.0.1:2222
#
# E2E_CPUS, E2E_MEMORY (MB) and E2E_CPU_QUOTA (percent of one core, as on burstable plans)
# size the VM like a small VPS. E2E_VERSIONS=latest installs the newest Xray and Hysteria2.
#   tool/e2e_vm.sh diagnose <dir>           save the server state and logs into <dir>
#
# The VM accepts root with the password "kitsune-ci", as a freshly rented VPS would. A separate
# CI key is also authorized so that diagnostics work after the installer turns passwords off.
set -euo pipefail

WORK="${E2E_WORK:-${RUNNER_TEMP:-/tmp}/kitsune-e2e}"
SSH_PORT=2222
PASSWORD=kitsune-ci

die() { echo "error: $*" >&2; exit 1; }

vm_ssh() {
  ssh -i "$WORK/ci_key" -p "$SSH_PORT" -o BatchMode=yes -o ConnectTimeout=15 \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR root@127.0.0.1 "$@"
}

write_seed() {
  cat >"$WORK/meta-data" <<EOF
instance-id: kitsune-e2e
local-hostname: kitsune-e2e
EOF
  cat >"$WORK/user-data" <<EOF
#cloud-config
disable_root: false
ssh_pwauth: true
chpasswd:
  expire: false
  users:
    - name: root
      password: $PASSWORD
      type: text
write_files:
  - path: /root/.ssh/authorized_keys
    permissions: '0600'
    content: |
      $(cat "$WORK/ci_key.pub")
$([[ "${E2E_VERSIONS:-}" == latest ]] && printf '%s\n' '  - path: /etc/kitsune/versions.env' '    content: |' \
  '      XRAY_VERSION=latest' '      HY_VERSION=latest')
  - path: /etc/ssh/sshd_config.d/50-ci.conf
    content: |
      PermitRootLogin yes
      PasswordAuthentication yes
runcmd:
  - systemctl reload ssh
EOF
  cloud-localds "$WORK/seed.img" "$WORK/user-data" "$WORK/meta-data"
}

start() {
  local codename="${1:?codename required}" number
  case "$codename" in
    bookworm) number=12 ;;
    trixie) number=13 ;;
    *) die "unsupported Debian release: $codename" ;;
  esac
  mkdir -p "$WORK"
  local base="https://cloud.debian.org/images/cloud/$codename/latest"
  local image="debian-$number-genericcloud-amd64.qcow2"

  (cd "$WORK" &&
    curl -fsSLO --retry 3 "$base/$image" &&
    curl -fsSL --retry 3 "$base/SHA512SUMS" | grep " $image\$" | sha512sum -c -)
  qemu-img resize -q "$WORK/$image" 8G
  rm -f "$WORK/ci_key" "$WORK/ci_key.pub"
  ssh-keygen -q -t ed25519 -N '' -C kitsune-ci -f "$WORK/ci_key"
  write_seed

  local quota=()
  [[ -n "${E2E_CPU_QUOTA:-}" ]] && quota=(sudo systemd-run --scope --quiet -p "CPUQuota=${E2E_CPU_QUOTA}%" --uid="$(id -u)" --gid="$(id -g)")
  "${quota[@]}" qemu-system-x86_64 -enable-kvm -cpu host -smp "${E2E_CPUS:-1}" -m "${E2E_MEMORY:-1024}" \
    -drive "file=$WORK/$image,if=virtio,format=qcow2" \
    -drive "file=$WORK/seed.img,if=virtio,format=raw" \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$SSH_PORT-:22" \
    -device virtio-net-pci,netdev=net0 \
    -display none -serial "file:$WORK/serial.log" \
    -daemonize -pidfile "$WORK/qemu.pid"

  local _
  for _ in $(seq 100); do
    if vm_ssh 'timeout 300 cloud-init status --wait >/dev/null 2>&1; true' 2>/dev/null; then
      vm_ssh 'cat /etc/debian_version; sshd -V 2>&1 | head -n1; uname -r'
      return 0
    fi
    sleep 3
  done
  tail -n 60 "$WORK/serial.log" || true
  die "the VM did not come up"
}

diagnose() {
  local out="${1:?output directory required}"
  mkdir -p "$out"
  cp "$WORK/serial.log" "$out/serial.log" 2>/dev/null || true
  if ! vm_ssh true 2>"$out/ssh-error.txt"; then
    echo "SSH to the VM is not available. Last console lines:"
    tail -n 80 "$WORK/serial.log" 2>/dev/null || true
    return 0
  fi
  vm_ssh 'bash -s' >"$out/state.txt" 2>&1 <<'EOF' || true
section() { printf '\n===== %s\n' "$1"; }
section "memory";           free -m; swapon --show; dmesg | grep -iE 'out of memory|oom|killed process' | tail -n 20
section "processes";        ps -eo pid,ppid,etimes,stat,rss,wchan:24,args --forest
section "systemd jobs";     systemctl list-jobs --no-pager
section "failed units";     systemctl --failed --no-pager
section "fail2ban";         systemctl status fail2ban --no-pager -l; fail2ban-client status sshd
section "ssh";              sshd -T | grep -E '^(port|persourcepenalties|passwordauthentication|permitrootlogin) '
                            ls -l /etc/ssh/sshd_config.d
section "firewall";         ufw status verbose
section "listening";        ss -ltnup
section "xray / hysteria";  systemctl status xray hysteria-server --no-pager -l
EOF
  vm_ssh 'cat /var/log/kitsune-setup.log' >"$out/kitsune-setup.log" 2>&1 || true
  vm_ssh 'cat /root/kitsune/events.log' >"$out/events.log" 2>&1 || true
  vm_ssh 'journalctl -b --no-pager -o short-monotonic' >"$out/journal.txt" 2>&1 || true
  echo "Diagnostics saved to $out"
  grep -A12 '===== memory' "$out/state.txt" || true
  grep -A40 '===== processes' "$out/state.txt" | head -n 60 || true
  grep -A10 '===== systemd jobs' "$out/state.txt" || true
}

case "${1:-}" in
  start) start "${2:-}" ;;
  diagnose) diagnose "${2:-}" ;;
  *) die "usage: $0 start <codename> | diagnose <dir>" ;;
esac
