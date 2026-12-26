import '../services/connection_probe.dart';
import 'app_strings.dart';
import 'vpn_strings.dart';
import 'vpn_strings_en.dart';

/// English strings.
class EnStrings extends AppStrings {
  const EnStrings();

  @override
  VpnStrings get vpn => const EnVpnStrings();

  @override
  String get tagline => 'Change your face. Leave no trace.';
  @override
  String get cancel => 'Cancel';
  @override
  String get save => 'Save';
  @override
  String get done => 'Done';
  @override
  String get retry => 'Retry';
  @override
  String get skip => 'Skip';
  @override
  String get next => 'Next';
  @override
  String get close => 'Close';
  @override
  String get copy => 'Copy';
  @override
  String get copied => 'Copied';
  @override
  String get delete => 'Delete';
  @override
  String get notSet => 'Not set';
  @override
  String get auto => 'Auto';
  @override
  String get always => 'Always';
  @override
  String get unknownError => 'Something went wrong.';

  @override
  String get onboardingTitle => 'Your own VPN\nin 3 minutes';
  @override
  String get onboardingSubtitle =>
      'Your traffic changes its face and leaves no trace. Enter your VPS details and Kitsune sets everything up.';
  @override
  String get featureOwnServerTitle => 'Only your server';
  @override
  String get featureOwnServerText => 'No shared IPs, no third-party servers';
  @override
  String get featureNoLogsTitle => 'No logs';
  @override
  String get featureNoLogsText => 'Access logging is disabled on the server';
  @override
  String get featureKeysTitle => 'Your keys stay with you';
  @override
  String get featureKeysText => 'The password is used once, then key only';
  @override
  String get addFirstServer => 'Add your first server';
  @override
  String get whichVps => 'Which VPS should I pick?';
  @override
  String get vpsTipsTitle => 'Choosing a VPS';
  @override
  List<String> get vpsTips => const [
    'Debian 12 or Ubuntu 24.04, 1 vCPU and 1 GB RAM are enough.',
    'Pick a nearby location with low latency: the Netherlands, Finland, Germany or Sweden.',
    'Smaller hosting providers are blocked less often than large cloud networks.',
    'A cheap domain of your own makes the camouflage much stronger.',
  ];

  @override
  String get privacy => 'Privacy';
  @override
  String serverCount(int count) => count == 1 ? '1 server' : '$count servers';
  @override
  String serverSummary(int ready, int pending) =>
      pending == 0 ? '$ready ready' : '$ready ready · $pending need attention';
  @override
  String get chipNoLogs => 'No logs';
  @override
  String get chipDoh => 'DNS over DoH';
  @override
  String get chipKeysLocal => 'Keys stay on this phone';
  @override
  String get servers => 'Servers';
  @override
  String get addServer => 'Add server';
  @override
  String get showAddresses => 'Show IP addresses';
  @override
  String get hideAddresses => 'Hide IP addresses';
  @override
  String get statusReady => 'Ready';
  @override
  String get statusInstalling => 'Setting up';
  @override
  String get statusNotInstalled => 'Not set up';
  @override
  String get statusFailed => 'Needs attention';
  @override
  String get open => 'Open';
  @override
  String get copyConfig => 'Copy config';
  @override
  String get continueSetup => 'Continue setup';
  @override
  String securityScore(int score) => 'Security $score';

  @override
  String get newServer => 'New server';
  @override
  String get stepAccess => 'Step 1 of 2 · VPS access';
  @override
  String get hostLabel => 'IP address or domain';
  @override
  String get portLabel => 'SSH port';
  @override
  String get userLabel => 'User';
  @override
  String get signInMethod => 'Sign-in method';
  @override
  String get methodPassword => 'Password';
  @override
  String get methodKey => 'SSH key';
  @override
  String get passwordLabel => 'Password';
  @override
  String get passwordNote =>
      'The password is used once and never stored. Kitsune creates an ed25519 key, installs it on the server and signs in with it from then on.';
  @override
  String get privateKeyLabel => 'Private key';
  @override
  String get privateKeyHint => '-----BEGIN OPENSSH PRIVATE KEY-----';
  @override
  String get pasteFromClipboard => 'Paste from clipboard';
  @override
  String get passphraseLabel => 'Key passphrase (if any)';
  @override
  String get keyNote => 'The key is kept in this phone\'s encrypted storage and never leaves it.';
  @override
  String get checkAndContinue => 'Check and continue';
  @override
  String get connecting => 'Connecting to the server…';
  @override
  String get installingAccessKey => 'Installing the access key…';
  @override
  String get verifyingKey => 'Checking key sign-in…';
  @override
  String get fieldRequired => 'Required';
  @override
  String get invalidPort => 'Enter a port from 1 to 65535';

  @override
  String get errNoNetwork => 'No internet on the phone. Check Wi-Fi or mobile data.';
  @override
  String get errHostNotFound => 'Server not found: the address does not resolve. Check for typos.';
  @override
  String get errRefused =>
      'The server is up but refuses SSH connections on this port. Check the port number, or SSH may not be running.';
  @override
  String get errSshBlocked =>
      'The server is up but its SSH port does not answer. A firewall, or a temporary fail2ban ban of your IP address after failed sign-ins, is likely. Try another network, or wait 30 minutes.';
  @override
  String get errNoBanner =>
      'The server accepts the connection but SSH does not answer. The server is probably overloaded, out of memory or hung. Wait a few minutes; if it does not recover, reboot it from your hosting panel.';
  @override
  String get errSshRefused =>
      'The server accepts the connection but SSH closes it without answering. Since OpenSSH 9.8, SSH temporarily refuses an address after several aborted or failed sign-ins (for up to 10 minutes, and each new attempt extends it). Wait about 10 minutes without retrying; the server may also be overloaded.';
  @override
  String get errPasswordRejected =>
      'The server rejected the password. Check the password and user name; password sign-in may also be turned off on the server.';
  @override
  String get errCommandTimeout => 'The server took too long to answer a command. It may be overloaded.';
  @override
  String get errUnreachable =>
      'The server does not answer on any port. It may be off or frozen, or the IP address is wrong. Check it in your hosting panel.';
  @override
  String get errTimeout =>
      'SSH started answering but did not finish signing in. The server is probably overloaded. Wait a few minutes and try again.';
  @override
  String get errAuthFailed =>
      'The server rejected this phone\'s key. The key may have been removed from the server, or the user name is wrong.';
  @override
  String get errKeyInvalid => 'The private key cannot be read. Check the text and passphrase.';
  @override
  String get errHostKeyChanged =>
      'The server identity changed since the last connection. If you did not reinstall the server, someone may be intercepting the connection.';
  @override
  String get errNeedsRoot => 'Root access is required: sign in as root or as a user with passwordless sudo.';
  @override
  String get errKeyRejected =>
      'The key was installed, but the server rejects it. Check that key authentication is enabled in sshd.';
  @override
  String get errConnectionLost => 'The connection dropped. Kitsune will reconnect when the server answers again.';

  @override
  String get options => 'Options';
  @override
  String get stepOptions => 'Step 2 of 2';
  @override
  String get recommendedBanner => 'Recommended settings are already selected. You can just tap Install.';
  @override
  String get sectionCamouflage => 'Camouflage';
  @override
  String get ownDomain => 'Own domain';
  @override
  String get ownDomainHint => 'Strongest: the VPN looks like your website';
  @override
  String get domainLabel => 'Domain';
  @override
  String get emailLabel => 'E-mail for Let\'s Encrypt (optional)';
  @override
  String get domainDialogNote =>
      'Create an A record pointing to the server IP. In Cloudflare keep proxying off (grey cloud).';
  @override
  String get camouflageSite => 'Camouflage site';
  @override
  String get camouflageSiteHint => 'A fast site with TLS 1.3 is picked for you';
  @override
  String get camouflageDialogNote => 'Leave empty to pick automatically. The site must support TLS 1.3 and HTTP/2.';
  @override
  String get sectionProtocols => 'Protocols';
  @override
  String get protocolMain => 'VLESS + XHTTP + REALITY';
  @override
  String get protocolMainHint => 'Main · TCP 443';
  @override
  String get hysteria => 'Hysteria2';
  @override
  String get hysteriaHint => 'Backup · UDP 443';
  @override
  String get obfuscation => 'Salamander obfuscation';
  @override
  String get obfuscationHint => 'If your provider throttles QUIC';
  @override
  String get sectionProtection => 'Protection and privacy';
  @override
  String get firewall => 'Firewall';
  @override
  String get firewallHint => 'Only SSH and VPN stay open';
  @override
  String get adblock => 'Ad blocking';
  @override
  String get adblockHint => 'Ads and trackers are cut on the server';
  @override
  String get keyOnly => 'Key-only sign-in';
  @override
  String get keyOnlyHint => 'SSH passwords will be disabled';
  @override
  String get sectionChecks => 'Check after install';
  @override
  String get testSites => 'Sites that do not open';
  @override
  String get testSitesHint => 'We will test them through the tunnel';
  @override
  String get testSitesDialogNote => 'Comma-separated, for example: example.com, site.org';
  @override
  String get installVpn => 'Install VPN';

  @override
  String get installing => 'Installing';
  @override
  String stepOf(int index, int total) => 'Step $index of $total';
  @override
  String get minimizeNote => 'You can leave this screen: the setup keeps running on the server.';
  @override
  String get detailedLog => 'Detailed log';
  @override
  String get minimize => 'Hide';
  @override
  String get stepFailed => 'Step failed';
  @override
  String stepsSaved(int count) => '$count steps are done and saved. Retrying takes only a few seconds.';
  @override
  String get retryStep => 'Retry step';
  @override
  String get skipStep => 'Skip';
  @override
  String get fullLog => 'Full log';
  @override
  String get optionalStep => 'Optional step, can be skipped';
  @override
  String get reconnecting => 'Reconnecting…';
  @override
  String get stepTakesLong => 'This step is taking longer than usual. It may still finish, or the server may be stuck.';
  @override
  String get restartInstall => 'Restart installation';
  @override
  String get restartInstallConfirm => 'All steps will run again from the beginning. Keys and configs are kept.';
  @override
  String connectStage(ConnectStage stage) => switch (stage) {
    ConnectStage.resolve => 'Looking up the server…',
    ConnectStage.tcp => 'Opening a connection…',
    ConnectStage.banner => 'Waiting for SSH to answer…',
    ConnectStage.handshake => 'Exchanging encryption keys…',
    ConnectStage.auth => 'Signing in with the key…',
    ConnectStage.ready => 'Connected',
  };
  @override
  String connectStageName(ConnectStage stage) => switch (stage) {
    ConnectStage.resolve => 'Address lookup',
    ConnectStage.tcp => 'Connection to the port',
    ConnectStage.banner => 'SSH answer',
    ConnectStage.handshake => 'Key exchange',
    ConnectStage.auth => 'Sign-in',
    ConnectStage.ready => 'Ready',
  };
  @override
  String get retryingAutomatically => 'Kitsune will retry automatically.';
  @override
  String retryingNow(String stage) => 'Trying again: $stage';
  @override
  String get waitingForInstaller => 'Connected. Waiting for the installer…';
  @override
  String get details => 'Details';
  @override
  String get diagnostics => 'Diagnostics';
  @override
  String get diagnosticsNote => 'Each step of connecting to the server and how long it took.';
  @override
  String get installerStopped => 'The installer stopped before finishing. Run it again: finished steps are kept.';
  @override
  String get connectionLostTitle => 'Connection lost';
  @override
  String get connectionLostText => 'The setup keeps running on the server. Reconnecting automatically…';

  @override
  Map<String, String> get stepTitles => const {
    'step_preflight': 'Checking the server',
    'step_packages': 'System packages',
    'step_network': 'Network · BBR · DNS over DoH',
    'step_xray_install': 'Installing Xray-core',
    'step_secrets': 'Keys and camouflage',
    'step_site': 'Camouflage site and certificate',
    'step_xray_config': 'Configuring Xray',
    'step_hysteria': 'Hysteria2 backup',
    'step_firewall': 'Firewall',
    'step_hardening': 'SSH protection and auto-updates',
    'step_links': 'Client configs',
    'step_verify': 'Testing the tunnels',
  };

  @override
  Map<String, String> get noteTemplates => const {
    'geodata_updated': 'Rule lists updated (ads, countries)',
    'geodata_stale': 'Rule lists could not be updated; the ones bundled with Xray are used',
    'os_unknown': 'Cannot detect the operating system.',
    'os_unsupported': 'Debian or Ubuntu is required, found: {os}.',
    'arch_unsupported': 'Unsupported processor architecture: {arch}.',
    'no_public_ip': 'Cannot detect the public IPv4 address.',
    'dns_mismatch': 'The A record of {domain} points to {resolved} instead of {ip}. Fix DNS (no proxying in Cloudflare), wait a few minutes and retry.',
    'xray_install_failed': 'Xray was not installed.',
    'x25519_failed': 'Failed to generate REALITY keys.',
    'no_sni_candidates': 'No camouflage site answered over TLS 1.3. Set the site manually.',
    'cert_failed':
        'Let\'s Encrypt did not issue a certificate. Make sure port 80/tcp is open at your provider and retry.',
    'nginx_config': 'nginx rejected its configuration.',
    'xray_config_rejected': 'Xray rejected the generated config.',
    'port_busy': 'Port {port}/{proto} is used by "{process}". Stop that service and retry.',
    'xray_not_running': 'Xray did not start.',
    'hy_install_failed': 'Hysteria2 was not installed.',
    'download_failed': 'Could not download {url}. Check the server\'s internet access.',
    'checksum_mismatch': 'The download from {url} failed its integrity check and was not used.',
    'hy_user_missing': 'The Hysteria2 installer did not create its service user.',
    'hy_not_running': 'Hysteria2 did not start.',
    'client_config_rejected': 'Xray rejected the generated client config. See the step log for the reason.',
    'tunnel_failed': 'The main tunnel did not pass the test.',
    'xui_detected': 'An x-ui panel is running and may occupy port {port}.',
    'sni_unreachable': '{sni} did not answer over TLS 1.3; REALITY may not work with it.',
    'no_domain': 'Without your own domain the camouflage is weaker.',
    'fail2ban_failed': 'fail2ban did not start (not critical).',
    'sshd_test_failed': 'sshd rejected the change; password sign-in stays enabled.',
    'no_sshd_include': 'sshd_config has no include directory; password sign-in stays enabled.',
    'resources': 'CPU: {cpus}, memory: {ram_mb} MB, swap: {swap_mb} MB, free disk: {disk_free_mb} MB',
    'os_too_old': 'This system is too old: {os}. Debian 11+ or Ubuntu 20.04+ is required.',
    'container_vps': 'This VPS is a {virt} container: the firewall and TCP BBR may not work. A KVM VPS is recommended.',
    'disk_full': 'Only {disk_free_mb} MB of disk space is free; at least 1.2 GB is needed.',
    'ram_too_low': 'The server has {ram_mb} MB of memory; at least 512 MB is needed.',
    'ram_low': 'Only {ram_mb} MB of memory: the install will be slower than usual.',
    'cpu_throttled': 'The hosting gives this server only part of a CPU core right now ({steal}% is taken away). The install may take 10-20 minutes; Kitsune keeps waiting.',
    'swap_added': 'Added a 1 GB swap file so the server does not run out of memory.',
    'apt_busy': 'The system\'s own updates are still running; the install continues anyway.',
    'apt_waited': 'Waited {seconds} s for the system\'s own updates to finish.',
    'ssh_penalties_off': 'OpenSSH connection penalties turned off; fail2ban guards SSH.',
    'ip': 'Public IP: {ip}',
    'keys_new': 'New REALITY keys generated',
    'keys_reused': 'Saved keys reused, links stay the same',
    'sni_auto': 'Camouflage site: {sni}',
    'sni_manual': 'Camouflage site: {sni}',
    'sni_self_steal': 'Camouflage: your site {domain}',
    'adblock_on': 'Ad blocking enabled',
  };

  @override
  String get clients => 'Configs';
  @override
  String get addClient => 'Add config';
  @override
  String get noClients => 'No configs yet. Add one to connect a device.';
  @override
  String get clientNameLabel => 'Name';
  @override
  String get clientNameHint => 'For example, Mom\'s phone';
  @override
  String get clientNameInvalid => '1 to 40 characters';
  @override
  String get validity => 'Valid for';
  @override
  String get validityNever => 'No expiry';
  @override
  String get validityDay => '1 day';
  @override
  String get validity3Days => '3 days';
  @override
  String get validity30Days => '30 days';
  @override
  String get validityCustom => 'Pick a date';
  @override
  String get create => 'Create';
  @override
  String get expired => 'Expired';
  @override
  String get pasteHint => 'Import it in any app that supports Xray: from the clipboard or by scanning the QR code.';
  @override
  String get revoke => 'Revoke';
  @override
  String get revoked => 'Config revoked';
  @override
  String get errNameTaken => 'A config with this name already exists.';
  @override
  String get errServerBusy => 'The server is busy with another change. Try again in a minute.';
  @override
  String get addDevice => 'Add device';
  @override
  String get addDeviceNote =>
      'Paste the access code shown by Kitsune on the other phone. That phone will be able to manage this server.';
  @override
  String get accessCode => 'Access code';
  @override
  String get accessCodeInvalid => 'This is not a Kitsune access code.';
  @override
  String get deviceAdded => 'Device added. Tap “Connect” on the other phone.';
  @override
  String get serverAdopted => 'The server is already set up, so it was added without installing.';
  @override
  String get methodOtherPhone => 'Other phone';
  @override
  String get otherPhoneNote =>
      'Kitsune creates a key for this phone. On the phone that already manages the server, open the server, tap ⋮ → Add device and paste the code.';
  @override
  String get getAccessCode => 'Get access code';
  @override
  String get accessCodeReady => 'Access code for this phone';
  @override
  String get share => 'Share';
  @override
  String get connect => 'Connect';
  @override
  String get firstClientName => 'Main';
  @override
  String validUntil(String date) => 'Until $date';
  @override
  String revokeConfirm(String name) => '“$name” will lose access right away. This cannot be undone.';
  @override
  String get configFormat => 'Config format';
  @override
  String get formatSmart => 'Smart';
  @override
  String get formatFull => 'Full';
  @override
  String get formatLink => 'Link';
  @override
  String get formatSmartHint =>
      'Recommended. Local sites go direct, everything else through the VPN; DNS only through the tunnel.';
  @override
  String get formatFullHint => 'All traffic and DNS through the VPN, including local sites.';
  @override
  String get formatLinkHint => 'A vless:// link. Works in almost any client; DNS settings stay up to the client.';
  @override
  String get qrCode => 'QR';
  @override
  String get backupLink => 'Backup';
  @override
  String get backupCopied => 'Hysteria2 backup link copied';
  @override
  String get noBackup => 'Hysteria2 is not installed on this server';
  @override
  String get reinstall => 'Reinstall or update';
  @override
  String get deleteServer => 'Remove from app';
  @override
  String get deleteServerConfirm =>
      'The server and its key will be removed from this phone. The VPN on the server keeps working.';
  @override
  String get checkSecurity => 'Check security';
  @override
  String get notInstalledYet => 'The VPN is not installed on this server yet.';

  @override
  Map<String, String> get verifyTemplates => const {
    'svc_xray': 'Xray is running',
    'svc_xray_down': 'Xray is not running',
    'tunnel_xhttp': 'Tunnel works · {seconds} s',
    'tunnel_xhttp_failed': 'Main tunnel test failed',
    'masquerade': 'Camouflage active',
    'masquerade_failed': 'Camouflage site did not open',
    'tunnel_hy2': 'Hysteria2 backup ready',
    'tunnel_hy2_failed': 'Hysteria2 test failed',
    'svc_hy2_down': 'Hysteria2 is not running',
    'adblock': 'Ads are blocked',
    'adblock_failed': 'Ad blocking did not work',
    'firewall': 'Firewall active',
    'firewall_off': 'Firewall is off',
    'cert': 'Certificate valid',
    'cert_missing': 'Certificate not found',
    'site_ok': '{host} opens',
    'site_nxdomain': '{host} does not exist',
    'site_unreachable': '{host} did not respond',
    'site_dns_hijack': 'Hosting DNS hides {host}',
  };

  @override
  String get security => 'Security';
  @override
  String get checkedNow => 'checked just now';
  @override
  String get checkAgain => 'Check again';
  @override
  String checksDone(int count) => 'Checks done: $count';
  @override
  String get auditing => 'Checking the server…';
  @override
  String get riskLow => 'Low risk';
  @override
  String get riskMedium => 'Medium risk';
  @override
  String get riskHigh => 'High risk';
  @override
  String issuesSummary(int issues, int tips) {
    final i = issues == 1 ? '1 issue' : '$issues issues';
    final t = tips == 1 ? '1 tip' : '$tips tips';
    return '$i · $t';
  }

  @override
  String passedSummary(int count) => '$count checks passed';
  @override
  String get needsFixing => 'Needs fixing';
  @override
  String get allGood => 'All good';
  @override
  String fixIssues(int count) => count == 1 ? 'Fix 1 issue' : 'Fix $count issues';
  @override
  String get nothingToFix => 'Nothing to fix';
  @override
  String get severityHigh => 'High';
  @override
  String get severityMid => 'Medium';
  @override
  String get severityLow => 'Tip';

  @override
  Map<String, String> get areaNames => const {
    'ssh': 'SSH access',
    'network': 'Network',
    'updates': 'Updates',
    'privacy': 'Privacy',
    'system': 'System',
  };

  @override
  Map<String, String> get checkIssueTitles => const {
    'geodata': 'Ad lists are {days} days old',
    'ssh_password': 'Password sign-in is enabled',
    'foreign_keys': 'Other SSH keys: {count}',
    'firewall': 'Firewall is off',
    'open_ports': 'Open ports: {ports}',
    'fail2ban': 'No brute-force protection',
    'auto_updates': 'Automatic updates are off',
    'pending_updates': 'Updates available: {count}',
    'reboot_required': 'Reboot required',
    'journald': 'Logs are kept indefinitely',
    'xray_logs': 'Xray logs visited sites',
    'hoster_agent': 'Hosting provider agent is running',
    'time_sync': 'Clock is not synchronized',
    'secret_files': 'VPN keys are readable by everyone',
    'vpn_updates': 'VPN software is outdated',
    'ssh_port': 'SSH on the default port 22',
    'sudo_users': 'Users with sudo: {users}',
  };

  @override
  Map<String, String> get checkIssueDetails => const {
    'geodata': 'New ad domains are not blocked until the lists are refreshed. They update daily on servers set up by this version; older setups need Reinstall.',
    'ssh_password':
        'Bots try passwords around the clock. You already sign in with a key, so passwords can be disabled.',
    'foreign_keys': 'Besides this phone, the server accepts these keys: {keys}. Keep the ones you know, such as your computer\'s; unknown keys allow signing in behind your back.',
    'firewall': 'Every service on the server is reachable from the internet. UFW will keep only SSH and VPN open.',
    'open_ports':
        'Reachable from the internet: {services}. They will be closed in the firewall and keep working locally.',
    'fail2ban': 'Nothing bans addresses that keep guessing SSH credentials.',
    'auto_updates': 'Vulnerability fixes are not installed automatically.',
    'pending_updates': 'Security updates among them: {security}. Installing takes a couple of minutes.',
    'reboot_required': 'Updated system parts take effect after a reboot. The VPN will be down for about a minute.',
    'journald': 'The system remembers who signed in and connected, and when. Retention will be limited to one day.',
    'xray_logs': 'Addresses of the sites you open through the VPN end up in the Xray log.',
    'hoster_agent': 'qemu-guest-agent lets the provider run commands on the server. Disabling it may break password reset in the provider\'s panel.',
    'time_sync': 'REALITY is sensitive to clock drift: the VPN may fail to connect.',
    'secret_files': 'Any local user or hacked service can read VPN keys from: {files}. Access will be limited to root and the VPN services.',
    'vpn_updates': 'New versions: {versions}. Use Reinstall in the server menu: keys and client configs stay the same.',
    'ssh_port': 'Not protection by itself, but it removes scanner noise from the logs. Change it manually.',
    'sudo_users': 'Make sure you know each of them. Kitsune never removes users.',
  };

  @override
  Map<String, String> get checkOkTitles => const {
    'geodata': 'Ad lists are fresh',
    'ssh_password': 'Key-only sign-in',
    'foreign_keys': 'No other keys',
    'firewall': 'Firewall active',
    'open_ports': 'No extra open ports',
    'fail2ban': 'fail2ban running',
    'auto_updates': 'Auto-updates on',
    'pending_updates': 'System up to date',
    'reboot_required': 'No reboot needed',
    'journald': 'Short log retention',
    'xray_logs': 'Xray logs off',
    'hoster_agent': 'No provider agent',
    'time_sync': 'Clock in sync',
    'secret_files': 'VPN keys are protected',
    'vpn_updates': 'VPN software is up to date',
  };

  @override
  String get fixing => 'Fixing';
  @override
  String issueOf(int index, int total) => 'Issue $index of $total';
  @override
  String get whyItMatters => 'Why it matters';
  @override
  String get whatWeDo => 'What we will do';
  @override
  String get safetyNote =>
      'Safety net: if the change locks you out, the server reverts it automatically in 90 seconds.';
  @override
  String get applyFix => 'Apply fix';
  @override
  String get applying => 'Applying…';
  @override
  String get verifyingAccess => 'Checking that you still have access…';
  @override
  String get nextIssue => 'Next issue';
  @override
  String get seeResult => 'See the result';
  @override
  String accessLost(int seconds) =>
      'Could not reconnect after the change. The server will revert it automatically within $seconds seconds.';

  @override
  Map<String, String> get fixDescriptions => const {
    'geodata': 'Download the latest ad and routing lists.',
    'ssh_password': 'Turn off password sign-in for SSH. Your key keeps working.',
    'foreign_keys': 'Remove every key except this phone\'s. A backup copy is kept on the server.',
    'firewall': 'Enable UFW and allow only SSH and the VPN ports.',
    'open_ports': 'Close the extra ports in the firewall.',
    'fail2ban': 'Install fail2ban to ban addresses that guess SSH credentials.',
    'auto_updates': 'Enable unattended security updates.',
    'pending_updates': 'Install the available updates.',
    'reboot_required': 'Reboot the server.',
    'journald': 'Keep system logs for one day only.',
    'xray_logs': 'Turn off the Xray access log and delete the old one.',
    'hoster_agent': 'Stop and disable the hosting provider agent.',
    'time_sync': 'Enable clock synchronization.',
    'secret_files': 'Allow only root and the VPN services to read the key files.',
  };

  @override
  Map<String, String> get fixResults => const {
    'geodata_updated': 'Ad and routing lists updated.',
    'geodata_failed': 'The lists could not be downloaded. Try again later.',
    'ssh_password_off': 'Password sign-in disabled. Key sign-in verified.',
    'keys_removed': 'Removed keys: {count}. A backup copy was saved.',
    'firewall_on': 'Firewall enabled: SSH and VPN stay open.',
    'ports_closed': 'Closed in the firewall: {ports}.',
    'fail2ban_on': 'fail2ban enabled: 8 failed attempts in 10 minutes ban an address for 30 minutes.',
    'auto_updates_on': 'Security updates will be installed automatically.',
    'updated': 'Updates installed.',
    'rebooting': 'The server is rebooting. The VPN will be back in about a minute.',
    'journald_limited': 'Logs are kept for one day at most.',
    'xray_logs_off': 'Xray access log disabled.',
    'secret_files_protected': 'Access to VPN keys is limited to root and the VPN services.',
    'agent_off': 'Provider agent disabled.',
    'ntp_on': 'Time synchronization enabled.',
    'already_ok': 'Already fixed.',
    'bad_id': 'Invalid request.',
    'busy': 'This fix is already running on the server.',
    'confirmed': 'Change confirmed.',
    'install_failed': 'A required package could not be installed. Check the server\'s internet access and try again.',
    'no_authorized_keys': 'The SSH key file was not found.',
    'no_rollback': 'There is nothing to undo for this fix.',
    'no_sshd_include': 'The SSH settings cannot be changed automatically on this server.',
    'no_xray_config': 'The Xray config was not found.',
    'ntp_failed': 'Clock synchronization could not be enabled.',
    'rollback_failed': 'The change could not be undone.',
    'sshd_rejected': 'SSH rejected the setting, so nothing was changed.',
    'undone': 'Change undone.',
    'unknown_command': 'The server script is outdated. Update the app and try again.',
    'unknown_fix': 'The server script is outdated. Update the app and try again.',
    'package_lock_busy': 'Another package manager has been busy for 20 minutes. Try again later.',
    'upgrade_failed': 'The updates could not be installed. Try again in a few minutes.',
    'would_lock_out': 'No keys would be left, so nothing was removed to keep your access.',
    'xray_rejected': 'Xray rejected the new config, so nothing was changed.',
    'service_failed': 'The service did not start after the change, so it was rolled back.',
  };

  @override
  String get serverProtected => 'Server protected';
  @override
  String get serverImproved => 'Server is safer now';
  @override
  String scoreChange(int before, int after) => 'Was $before → now $after';
  @override
  String get changes => 'What changed';
  @override
  String get noChanges => 'No changes were made.';
  @override
  String get undo => 'Undo';
  @override
  String get undone => 'Change reverted';
}
