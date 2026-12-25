# Server protocol

The Kitsune app drives two Bash scripts over SSH. Both can also be run by hand.

| Script | Purpose |
|---|---|
| `kitsune-setup.sh` | Installs and configures Xray-core (VLESS + XHTTP + REALITY), Hysteria2, firewall and hardening; produces client configs. Idempotent: re-running keeps keys and links. |
| `kitsune-security.sh` | Audits the host and applies fixes with automatic rollback. |
| `kitsune-clients.sh` | Lists, adds and revokes clients; cuts access of expired clients. Must sit next to `kitsune-setup.sh`. |
| `kitsune-authorize-key.sh` | Installs a public key where sshd reads it and repairs permissions that make sshd ignore keys. |

Both require root and support Debian 11+ and Ubuntu 20.04+.

## kitsune-setup.sh

```sh
sudo bash kitsune-setup.sh params.env
```

### Parameters (`params.env`)

| Variable | Default | Description |
|---|---|---|
| `DOMAIN` | *(empty)* | Own domain for self-steal camouflage. The A record must point to the server. |
| `EMAIL` | *(empty)* | Let's Encrypt account e-mail (optional). |
| `REALITY_SNI` | `auto` | Camouflage site when no domain is set; `auto` picks the fastest TLS 1.3 + HTTP/2 candidate. |
| `DEFAULT_CLIENT` | `main` | Name of the client created on the first install. Any text up to 40 characters. |
| `CLIENTS` | | Comma-separated names (`[A-Za-z0-9_-]`) to create several clients on the first install instead. |
| `SSH_PORT` | `22` | SSH port kept open in the firewall. |
| `XRAY_PORT` | `443` | VLESS TCP port. |
| `ENABLE_HY` | `1` | Install the Hysteria2 fallback. |
| `HY_PORT` | `443` | Hysteria2 UDP port. |
| `HY_OBFS` | `0` | Enable Salamander obfuscation for Hysteria2. |
| `ENABLE_FW` | `1` | Enable UFW with only SSH and VPN ports open. |
| `DISABLE_PASSWORD` | `0` | Disable SSH password login. |
| `ADBLOCK` | `0` | Block ad and tracker domains (`geosite:category-ads-all`). |
| `TEST_SITES` | *(empty)* | Comma-separated hosts to test through the tunnel after installation. |
| `REGENERATE` | `0` | Discard saved keys and issue new links. |
| `EVENTS` | `0` | Emit machine-readable events (below). |
| `SKIP` | *(empty)* | Space-separated step ids to skip (only skippable steps). |
| `RESUME` | `0` | Continue a failed run: steps it finished are reported as `ok` without running again. Ignored when the scripts or settings changed. |

State is kept in `/etc/kitsune/state.env`; the detailed log is `/var/log/kitsune-setup.log`.
Client files are written to `out/` next to `params.env`.

### Events

With `EVENTS=1` every event is a single stdout line:

```
@@KITSUNE {"e":"step","i":3,"n":11,"id":"step_network","title":"Network: IP, DNS, TCP BBR","skippable":false}
```

| `e` | Fields | Meaning |
|---|---|---|
| `step` | `i`, `n`, `id`, `title`, `skippable` | A step started. |
| `activity` | `i`, `text` | Latest log line of the running step. |
| `ok` | `i`, `id`, `sec`, `notes` | The step finished. |
| `skipped` | `i`, `id` | The step was skipped via `SKIP`. |
| `fail` | `i`, `id`, `code`, `sec`, `skippable`, `notes`, `log` | The step failed; the script exits with code 10. |
| `result` | `summary` | Contents of `out/summary.json`. |
| `done` | | Installation finished. |

A note is `{"level":"info|warn|error","code":"…","text":"…","args":{…}}`. `text` is an English fallback;
clients localize by `code` and `args`.

Step ids: `step_preflight`, `step_packages`, `step_network`, `step_xray_install`, `step_secrets`,
`step_site`, `step_xray_config`, `step_hysteria`, `step_firewall`, `step_hardening`, `step_links`, `step_verify`.

Error codes: `os_unknown`, `os_unsupported`, `arch_unsupported`, `no_public_ip`, `dns_mismatch`,
`xray_install_failed`, `x25519_failed`, `no_sni_candidates`, `cert_failed`, `nginx_config`,
`xray_config_rejected`, `port_busy`, `xray_not_running`, `hy_install_failed`, `hy_user_missing`,
`hy_not_running`, `client_config_rejected`, `clients_failed`, `clients_script_missing`, `download_failed`,
`checksum_mismatch`, `tunnel_failed`.

The ad and routing lists (`geosite.dat`, `geoip.dat`) are refreshed daily by `kitsune-geodata.timer`
through the pinned Xray installer, which checks their SHA-256; Xray and Hysteria2 restart only when the
lists changed.

Clients are created only on the first install; later installs keep the registry untouched. A server set
up before the registry existed keeps its clients and their credentials.

### Summary

```json
{
  "server_ip": "203.0.113.7",
  "domain": "",
  "reality_sni": "www.samsung.com",
  "adblock": true,
  "hysteria": true,
  "clients": [
    {
      "id": "c3f9a1b2",
      "name": "Main",
      "created": 1797700000,
      "expires": 0,
      "active": true,
      "vless": "vless://…",
      "hysteria2": "hysteria2://…",
      "subscription_url": "",
      "smart_json": { "…": "full Xray client config, local sites direct" },
      "full_json": { "…": "full Xray client config, everything through the VPN" }
    }
  ],
  "verify": [ { "status": "ok", "code": "tunnel_xhttp", "text": "…", "args": { "seconds": "0.32" } } ]
}
```

## kitsune-clients.sh

```sh
sudo bash kitsune-clients.sh probe
sudo bash kitsune-clients.sh list
sudo bash kitsune-clients.sh add <name> [expires]
sudo bash kitsune-clients.sh revoke <id>
sudo bash kitsune-clients.sh sync
```

Every command prints one JSON line; failures are `{"ok":false,"code":"…","error":"…"}`.

- `probe` → `{"ok":true,"compatible":true}` when the server runs a Kitsune setup (Xray inbound
  `vless-xhttp-reality` with REALITY and saved keys), otherwise `"compatible":false` with a `reason`.
  The app uses it to add an already set-up server without installing.
- `list` → `{"ok":true,"server":{server_ip, domain, reality_sni, adblock, hysteria},"clients":[…]}` with
  clients in the summary format above.
- `add` → `{"ok":true,"client":{…}}`. `expires` is a Unix time; `0` (default) never expires.
- `revoke` deletes the client and cuts its access at once.
- `sync` applies the registry to Xray, Hysteria2 and subscriptions, restarting a service only when its
  client list changed. A systemd timer (`kitsune-clients.timer`) runs it every 5 minutes, so expired
  clients lose access within 5 minutes; they stay in the list with `"active":false` until revoked.

The first command on a server set up by an older version builds `/etc/kitsune/server.env` and
`/etc/kitsune/clients.json` from the live configs. Error codes: `not_compatible`, `invalid_name`,
`invalid_expiry`, `name_taken`, `not_found`, `xray_rejected`, `busy`.

## kitsune-security.sh

```sh
sudo TRUSTED_KEYS="AAAA… AAAA…" bash kitsune-security.sh audit
sudo bash kitsune-security.sh apply <id>
sudo bash kitsune-security.sh confirm <id>
sudo bash kitsune-security.sh undo <id>
```

`TRUSTED_KEYS` lists base64 bodies of public keys the client uses; such keys are never reported or removed.
Every other key is reported, whatever its comment says, because a comment can be forged.

### audit

```json
{
  "ok": true,
  "score": 64,
  "ssh_port": 22,
  "hostname": "vps",
  "checks": [
    { "id": "open_ports", "status": "issue", "severity": "mid", "area": "network",
      "fixable": true, "risky": true, "title": "…", "detail": "…", "args": { "ports": "8080/tcp" } }
  ]
}
```

The score starts at 100 and loses 15, 8 and 3 points per `high`, `mid` and `low` issue.

Check ids: `ssh_password`, `foreign_keys`, `firewall`, `open_ports`, `fail2ban`, `auto_updates`,
`pending_updates`, `reboot_required`, `journald`, `xray_logs`, `hoster_agent`, `time_sync`,
`ssh_port` (advice), `sudo_users` (advice).

### apply / confirm / undo

```json
{ "ok": true, "id": "firewall", "code": "firewall_on", "message": "…", "needs_confirm": true, "rollback_in": 90, "args": {} }
{ "ok": false, "id": "firewall", "code": "install_failed", "error": "…" }
```

Fixes marked `risky` change SSH access or the firewall. They arm a rollback that runs after
`rollback_in` seconds unless the client opens a **new** SSH connection and calls `confirm`.
Every fix stores a rollback script, so `undo` can revert it later.
