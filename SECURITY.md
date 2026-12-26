# Security policy

## Reporting a vulnerability

Please report vulnerabilities privately through
[GitHub security advisories](../../security/advisories/new) rather than in public issues.
Include the affected version, steps to reproduce and the impact you expect.

## Security model

- **No backend.** The app talks to the servers and subscriptions the user adds. A running VPN session
  also opens connectivity test pages of Google and Cloudflare through the tunnel.
- **Keys stay on the device.** The app generates an Ed25519 key per server; private keys,
  passphrases and host key fingerprints are kept in Android encrypted storage and excluded
  from backups. A password, when used, is sent once to install the key and is never stored.
- **Host keys are pinned on first use.** The SHA-256 host key fingerprint seen when a server is
  added is stored, and later connections fail if it changes. The very first connection cannot
  be verified this way, so add servers over a network you trust.
- **Configs are copied as sensitive data.** Android hides them in clipboard previews, and the app
  is hidden from the recent-apps preview on Android 13 and newer.
- **Server scripts** run as root. Third-party installers are pinned to reviewed commits and
  checked against SHA-256 hashes before they run; the Xray and Hysteria2 binaries are verified
  against the checksums published with each release. Secret files are readable only by root and
  the VPN services.
- **Risky fixes roll back automatically.** Changes to SSH or the firewall are reverted unless the
  app can still connect after applying them.

## Supply chain

- Dart dependencies are locked in `app/pubspec.lock` and scanned with
  [OSV-Scanner](https://github.com/google/osv-scanner) on every push and weekly.
- GitHub Actions are pinned to commit SHAs; Dependabot proposes updates for actions, Dart and
  Gradle dependencies.
