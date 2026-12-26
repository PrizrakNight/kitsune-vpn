<p align="center">
  <img src="docs/icon.png" width="128" alt="Kitsune icon">
</p>

<h1 align="center">Kitsune</h1>

<p align="center">
  <b>Your own VPN server and the client for it, in one Android app.</b><br>
  Set up in a few minutes from your phone. No terminal, no accounts, no subscriptions.
</p>

<p align="center">
  <a href="../../releases/latest"><b>Download the APK</b></a>
  ·
  <a href="#get-started">Get started</a>
  ·
  <a href="#for-developers">For developers</a>
</p>

<p align="center">
  <img src="docs/screenshots/08-vpn.png" width="240" alt="Connected: speed, address and blocked ads">
  <img src="docs/screenshots/05-install.png" width="240" alt="Installation in progress">
  <img src="docs/screenshots/09-swap.png" width="240" alt="List of VPNs with Swap">
</p>

Rent the cheapest VPS you can find, type its address and password into Kitsune, and tap **Install**.
A few minutes later your phone is connected to a private, censorship-resistant VPN that only you
control. You also get configs for every person and device you want to share it with, and a server that
keeps itself patched.

No VPS? The client works on its own too: add a config or a subscription you already have.

<p align="center">
  <img src="docs/screenshots/01-welcome.png" width="240" alt="Welcome screen">
</p>

There is no Kitsune cloud, no account and no telemetry.

## Get started

<p align="center">
  <img src="docs/get-started.png" width="100%" alt="Get started in four steps: install Kitsune, rent a VPS, set it up, connect">
</p>

1. **Install Kitsune.** Download `kitsune-<version>-arm64-v8a.apk` from the
   [latest release](../../releases/latest) (`universal` works on any phone if you are not sure),
   open it and allow installing from this source when Android asks. Each release lists the SHA-256 of
   every APK in `SHA256SUMS.txt`. Requires Android 7.0 or newer; the app is in English and Russian
   and follows your system language.
2. **Rent a VPS.** Any provider will do: Debian 11+ or Ubuntu 20.04+ with 1 CPU and 1 GB of RAM is
   plenty (512 MB is the minimum). A server outside your country works best.
3. **Set it up.** Tap **Add server**, enter the IP address and the root password from your
   provider's email (or paste an SSH key) and tap **Install VPN**. Kitsune signs in once, installs its own
   key and shows every step live. You can close the app: the installer keeps running on the server,
   and Kitsune picks up where it left off when you come back.
4. **Connect.** Tap **Connect** when the server is ready, or the big button on the **VPN** tab later. For other people and devices, copy a config
   and import it into Kitsune, [v2rayNG](https://github.com/2dust/v2rayNG) or any other Xray client,
   from the clipboard or by QR code.

Kitsune checks the server before installing and adapts to small plans: it waits for the system's own
updates, adds swap on servers with little memory and warns you when the provider throttles the CPU.

## What you get

**A VPN that is hard to block.** Kitsune installs [Xray-core](https://github.com/XTLS/Xray-core)
with VLESS + XHTTP + REALITY: to an observer, your traffic looks like an ordinary visit to a popular
website. A [Hysteria2](https://github.com/apernet/hysteria) backup tunnel is ready in case the main
one is throttled.

**Configs for everyone.** Make a separate config for each person or device, with an optional expiry
(1 day, 3 days, 30 days or any date). Copy it, show it as a QR code, and revoke it at any time
without touching the others. Configs work in any Xray client, such as
[v2rayNG](https://github.com/2dust/v2rayNG).

**Ads blocked, DNS private.** Ads and trackers are filtered on the server for every connected device,
and DNS goes over HTTPS, so sites blocked by DNS open normally. The recommended *Smart* config opens
Russian sites directly and sends everything else through the VPN.

**A server that stays safe.** The security audit scores your server, explains each problem in plain
words and fixes it with one tap. Changes to SSH or the firewall roll back by themselves if the app
cannot reconnect afterwards, so a fix can never lock you out.

<p align="center">
  <img src="docs/screenshots/03-server.png" width="240" alt="A ready server with its configs">
  <img src="docs/screenshots/06-security.png" width="240" alt="Security audit">
  <img src="docs/screenshots/07-fix.png" width="240" alt="Fix wizard">
</p>

## Built-in VPN client

You do not need another app to use your server: Kitsune connects to it by itself.

- **Stays connected.** The VPN runs apart from the app. It comes back after crashes, lost networks and,
  if you want, phone restarts.
- **Swap.** Check several VPNs, and Kitsune moves to the fastest working one when the main one fails or
  gets slow, then returns once it is stable.
- **You see what happens.** Live speed, a graph, traffic by day and by server, blocked ads and your
  address as sites see it. The speed is in the notification too, and there is a quick settings tile.
- **Smart routing.** Russian sites go directly, everything else through the VPN. Pick apps that bypass
  it, or only those that use it, and add your own rules.
- **Leak protection.** A kill switch, IPv6 blocking, encrypted DNS inside the tunnel and ad blocking on
  the phone. For the strictest mode, turn on *Block connections without VPN* in Android settings.
- **Works with any config.** VLESS, VMess, Trojan, Shadowsocks, Hysteria2, WireGuard, MASQUE, SOCKS and
  HTTP: from links, QR codes, files, subscriptions or Xray JSON.

<p align="center">
  <img src="docs/screenshots/11-connection.png" width="240" alt="Details of the connection with a speed graph">
  <img src="docs/screenshots/12-routing.png" width="240" alt="Routing modes and apps">
  <img src="docs/screenshots/10-settings.png" width="240" alt="Client settings">
</p>

## Privacy and security

- **Your keys stay on your phone.** SSH keys are generated on the device and kept in Android
  encrypted storage; a second phone gets access through an access code, never by copying keys.
- **No connection logs.** Xray does not log connections, and the security audit offers to keep
  system logs for one day only.
- **No backend.** Kitsune connects to your servers and the subscriptions you add. While the VPN is on,
  it also opens test pages of Google and Cloudflare through the tunnel to check that it works and to
  show your address.
- **Pinned and verified downloads.** Install scripts are pinned to reviewed commits and checked by
  hash; VPN binaries are verified against the release checksums.

See [SECURITY.md](SECURITY.md) for the security model and how to report a vulnerability.

---

## For developers

Kitsune is a Flutter app for Android plus a set of shell scripts that run on the server.

### Repository layout

```
app/          Flutter application (Android)
  android/    VPN service, quick settings tile and platform channels (Kotlin)
  lib/src/
    l10n/       English and Russian strings
    models/     Plain data types and parsers
    services/   SSH, installer, security auditor, access to the VPN service
    state/      Servers, VPN profiles and settings
    theme/      Palette, typography, Material theme
    ui/         Screens and widgets
  test/       Unit, widget, SSH and end-to-end tests
core/         VPN core (Go): Xray, share links, client configs, Swap
  profile/    Share links and Xray outbounds
  config/     Client configs
  swap/       Rules for moving between servers
  tunnel/     The running session
  bridge/     API for the app
server/       Shell scripts that run on the VPS (see server/PROTOCOL.md)
tool/         Developer and CI scripts
docs/         Icon and screenshots used by the README
```

The server scripts are the single source of truth for everything that happens on the VPS. The app
uploads them over SSH and reads machine-readable events from their output; the protocol is
documented in [server/PROTOCOL.md](server/PROTOCOL.md).

### Building

Requires Flutter (stable channel, 3.47 or newer), JDK 17, and Go 1.27 with the Android NDK for the
VPN core.

```sh
tool/sync_server_assets.sh   # bundle server/*.sh into the app
tool/build_core.sh           # build the VPN core and download its routing data
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Run `tool/sync_server_assets.sh` again after changing anything in `server/`, and `tool/build_core.sh`
after changing anything in `core/`.

#### Release signing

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

#### Releases

Pushing a tag such as `v0.1.0`, or running the Android workflow manually with **release** checked,
builds the APKs and publishes them as a GitHub release tagged with the version from `app/pubspec.yaml`.

### Testing

CI runs these checks on every change:

- `flutter analyze`, unit and widget tests (every screen in both languages, at phone size);
- tests of the VPN core: every protocol against the real Xray, and sessions that lose their server or
  network;
- the **client on an Android emulator** (`tool/e2e_android.py`), driven through the interface: it has to
  survive crashes, lost networks, dead servers and a reboot;
- SSH integration tests against a disposable Debian 13 SSH server in Docker;
- an **end-to-end install** on fresh Debian 12 and 13 cloud images under QEMU/KVM, with 1 vCPU and
  1 GB of RAM, plus a run with the CPU capped at 25% to mimic burstable VPS plans. The test drives the
  app's own installer code, times every step, checks SSH access, config management, a repeated
  install and the security audit, and collects the server state if anything fails or stalls.

Run the end-to-end test locally with `tool/e2e_vm.sh start trixie` and
`KITSUNE_E2E=127.0.0.1:2222:kitsune-ci flutter test test/e2e_install_test.dart`.

### Xray and Hysteria2 versions

The installer uses the releases pinned at the top of `server/kitsune-setup.sh`, which passed the
end-to-end tests. The **End-to-end install** workflow tries the newest releases every day; when they
pass, raise the pins there and in `server/kitsune-security.sh`. `tool/check_versions.sh` checks that
the generated client configs work with both older and current Xray.

### Screenshots

The README screenshots are rendered from the real screens with demo data:

```sh
cd app
KITSUNE_SCREENSHOTS=1 flutter test --update-goldens test/screenshots_test.dart
```

The **Screenshots** workflow does the same in CI.

### Using the server scripts without the app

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

### Security

See [SECURITY.md](SECURITY.md) for the security model and how to report a vulnerability.

The server installer pins the Xray and Hysteria2 install scripts to specific commits and checks
their SHA-256 (`XRAY_INSTALLER_*` and `HY_INSTALLER_*` in `server/kitsune-setup.sh`). To move to a
newer installer, review its diff, then update the commit in the URL and the hash together.
The VPN binaries themselves are verified against the checksums of their releases.

## License

[MIT](LICENSE). Bundled fonts (Inter, Space Grotesk, JetBrains Mono) are licensed under the
SIL Open Font License; see `app/assets/licenses/`. The client includes
[Xray-core](https://github.com/XTLS/Xray-core) under the Mozilla Public License 2.0.
