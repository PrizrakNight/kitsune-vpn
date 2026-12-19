<p align="center">
  <img src="docs/icon.png" width="128" alt="Kitsune icon">
</p>

<h1 align="center">Kitsune</h1>

<p align="center">
  Set up and harden your own VPN server from an Android phone.
</p>

---

Kitsune connects to a fresh VPS over SSH, installs a censorship-resistant VPN on it and hands you
ready-to-paste configs for any Xray client, such as [v2rayNG](https://github.com/2dust/v2rayNG). It also audits the server's
security and fixes common problems with automatic rollback.

No accounts, no backend, no telemetry: the app talks only to your server.

## Features

- **One-tap install** of [Xray-core](https://github.com/XTLS/Xray-core) with VLESS + XHTTP + REALITY
  and an optional [Hysteria2](https://github.com/apernet/hysteria) backup tunnel.
- **Recommended defaults**, every option can be changed before installing: own domain or REALITY
  camouflage site, client profiles, protocols, firewall, ad blocking, key-only SSH.
- **DNS over HTTPS** on the server, so sites blocked at the DNS level open normally.
- **Ad blocking** for every device connected through the VPN.
- **Live progress** with per-step retry and skip of optional steps. The installer keeps running if
  the phone disconnects, and the app re-attaches to it.
- **Configs per person or device**, each with its own key: add one with any name and an optional
  expiry (1 day, 3 days, 30 days or a date of your choice), copy it as smart routing JSON, full tunnel
  JSON or a `vless://` link, show a QR code, and revoke it at any time.
- **Already set-up servers are recognized**: adding a server that Kitsune has set up before skips the
  installation and brings in its configs.
- **Several phones per server**: a new phone shows an access code that a phone already managing the
  server authorizes, so private keys never leave the device that created them.
- **Security audit** with a score, a guided fix wizard and undo. Fixes that touch SSH or the
  firewall are rolled back automatically if the app cannot reconnect afterwards.
- **SSH keys stay on the phone.** Sign in once with a password and Kitsune installs its own
  Ed25519 key; private keys are kept in Android encrypted storage.
- English and Russian, picked from the system language (English by default).

## Requirements

- A VPS with Debian 11+ or Ubuntu 20.04+ (x86_64 or arm64), a public IPv4 address and root
  (or passwordless sudo) access.
- Android 7.0 (API 24) or newer.

## Install

Download the latest APK from [Releases](../../releases), or the `kitsune-apk` artifact of the most
recent [Android workflow run](../../actions/workflows/android.yml). Pick `arm64-v8a` for most modern
phones, or `universal` if unsure.

## Repository layout

```
app/          Flutter application (Android)
  lib/src/
    l10n/       English and Russian strings
    models/     Plain data types and parsers
    services/   SSH, installer, security auditor
    state/      Server store
    theme/      Palette, typography, Material theme
    ui/         Screens and widgets
  test/       Unit tests
server/       Shell scripts that run on the VPS (see server/PROTOCOL.md)
tool/         Developer scripts
docs/         Images used by the README
```

The server scripts are the single source of truth for everything that happens on the VPS. The app
uploads them over SSH and reads machine-readable events from their output; the protocol is
documented in [server/PROTOCOL.md](server/PROTOCOL.md).

## Building

Requires Flutter (stable channel, 3.47 or newer) and JDK 17.

```sh
tool/sync_server_assets.sh   # bundle server/*.sh into the app
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

`tool/sync_server_assets.sh` must be re-run after changing anything in `server/`.

### Release signing

Without signing configuration, release builds are signed with the debug key. To sign with your own
key, create `app/android/key.properties` (ignored by git):

```properties
storeFile=release.jks
storePassword=...
keyAlias=...
keyPassword=...
```

`storeFile` is resolved relative to `app/android/app/`. In CI, provide the repository secrets
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.

### Releases

Pushing a tag such as `v0.1.0`, or running the Android workflow manually with **release** checked,
builds the APKs and publishes them as a GitHub release tagged with the version from `app/pubspec.yaml`.

## Using the server scripts without the app

```sh
cat > params.env <<'ENV'
DEFAULT_CLIENT=phone
ADBLOCK=1
ENV
scp server/kitsune-setup.sh server/kitsune-clients.sh params.env root@SERVER:
ssh -t root@SERVER 'bash kitsune-setup.sh params.env'
```

Every parameter is optional; the full list is in [server/PROTOCOL.md](server/PROTOCOL.md).
Client configs are written to `out/` next to the parameter file; manage clients later with
`kitsune-clients.sh` (installed to `/usr/local/lib/kitsune/`).

## Security

See [SECURITY.md](SECURITY.md) for the security model and how to report a vulnerability.

The server installer pins the Xray and Hysteria2 install scripts to specific commits and checks
their SHA-256 (`XRAY_INSTALLER_*` and `HY_INSTALLER_*` in `server/kitsune-setup.sh`). To move to a
newer installer, review its diff, then update the commit in the URL and the hash together.
The VPN binaries themselves always come from the latest upstream release.

## License

[MIT](LICENSE). Bundled fonts (Inter, Space Grotesk, JetBrains Mono) are licensed under the
SIL Open Font License; see `app/assets/licenses/`.
