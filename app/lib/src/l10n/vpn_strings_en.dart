import 'vpn_strings.dart';

class EnVpnStrings extends VpnStrings {
  const EnVpnStrings();

  @override
  List<String> get byteUnits => const ['B', 'KB', 'MB', 'GB', 'TB'];

  @override
  String autoUpdate(int hours) => hours == 0 ? 'Update automatically' : 'Stop updating every $hours h';

  @override
  String get connect => 'Connect';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get phaseOff => 'Not connected';

  @override
  String get phaseConnecting => 'Connecting…';

  @override
  String get phaseConnected => 'Protected';

  @override
  String get phaseReconnecting => 'Reconnecting…';

  @override
  String get phaseOffline => 'No network';

  @override
  String get phaseFailed => 'Could not connect';

  @override
  String get offHint => 'Your traffic goes directly';

  @override
  String get connectingHint => 'Checking that the server responds';

  @override
  String get offlineHint => 'The VPN will come back together with the network';

  @override
  String get trafficHeld => 'The traffic is held back, nothing leaks past the VPN';

  @override
  String get download => 'Download';

  @override
  String get upload => 'Upload';

  @override
  String get ads => 'Ads';

  @override
  String get change => 'Change';

  @override
  String get add => 'Add';

  @override
  String get noProfiles => 'No VPN yet';

  @override
  String get noProfilesHint => 'Set up a server or add a config';

  @override
  String onReserve(String name) =>
      'On a reserve VPN: "$name" stopped responding or got slow. Kitsune will return once it is stable.';

  @override
  String modeTitle(String mode) => 'Mode: $mode';

  @override
  String get modeSmart => 'Smart';

  @override
  String get modeSmartRecommended => 'Smart — recommended';

  @override
  String get modeSmartText => 'Russian sites and services go directly, everything else through the VPN.';

  @override
  String get modeAll => 'All traffic';

  @override
  String get modeAllText => 'Everything goes through the VPN except for the apps below.';

  @override
  String get modeApps => 'Only selected apps';

  @override
  String get modeAppsText => 'Only the apps you pick use the VPN, the rest go directly.';

  @override
  String smartSummary(int apps) => 'Russian sites go directly · apps past the VPN: $apps';

  @override
  String allSummary(int apps) => 'Everything through the VPN · apps past it: $apps';

  @override
  String appsSummary(int apps) => 'Apps using the VPN: $apps';

  @override
  String milliseconds(int value) => '$value ms';

  @override
  String get noResponse => 'no response';

  @override
  String megabits(String value) => '$value Mbit/s';

  @override
  String kilobits(String value) => '$value kbit/s';

  @override
  String get connection => 'Connection';

  @override
  String get downloaded => 'Downloaded';

  @override
  String get uploaded => 'Uploaded';

  @override
  String get server => 'Server';

  @override
  String get protocol => 'Protocol';

  @override
  String get looksLike => 'Looks like';

  @override
  String get yourAddress => 'Your IP for sites';

  @override
  String get dns => 'DNS';

  @override
  String get dnsInTunnel => 'Through the tunnel, encrypted';

  @override
  String get reserve => 'Reserve';

  @override
  String get noReserve => 'None responds yet';

  @override
  String get whatHappened => 'What happened';

  @override
  String returnTo(String name) => 'Return to $name';

  @override
  String eventOutage(String name) => 'The previous VPN stopped responding, moved to $name';

  @override
  String eventSlow(String name) => 'The previous VPN got slow, moved to $name';

  @override
  String eventReturn(String name) => 'Returned to $name';

  @override
  String eventReconnect(String name) => '$name does not respond, connecting again';

  @override
  String eventSelected(String name) => 'Switched to $name';

  @override
  String eventConnected(String name) => 'Connected: $name';

  @override
  String eventLost(String name) => 'Lost the connection to $name';

  @override
  String get eventOffline => 'The phone has no network';

  @override
  String get usage => 'Traffic usage';

  @override
  String usagePeriod(int days) => 'Last $days days';

  @override
  String get byServer => 'By server';

  @override
  String get byDay => 'By day';

  @override
  String get noUsage => 'Nothing yet. Connect, and the traffic will be counted here.';

  @override
  String get clearUsage => 'Clear the traffic history?';

  @override
  String get clear => 'Clear';

  @override
  String get removedServer => 'Removed server';

  @override
  String get profiles => 'VPN';

  @override
  String get machines => 'My VPS';

  @override
  String get swapOn => 'If the main VPN fails or gets slow, Kitsune moves to the fastest of the checked ones.';

  @override
  String get swapOff => 'Off: Kitsune stays on the main VPN even if it fails.';

  @override
  String poolCount(int checked, int total) => 'Checked for Swap: $checked of $total';

  @override
  String get measure => 'Check latency';

  @override
  String get measureTcp => 'Check latency (TCP)';

  @override
  String get sortByLatency => 'Sort by latency';

  @override
  String get removeDuplicates => 'Remove duplicates';

  @override
  String get removeUnreachable => 'Remove those that do not respond';

  @override
  String removed(int count) => 'Removed: $count';

  @override
  String get search => 'Search';

  @override
  String get listHint => 'Tap a row to make it the main VPN. Check the ones Kitsune may move to on its own.';

  @override
  String get noProfilesText =>
      'Once a server is set up, its VPN appears here. You can also add a config from elsewhere.';

  @override
  String get primary => 'Main';

  @override
  String get standby => 'Reserve';

  @override
  String inSwap(String name) => '$name in the Swap list';

  @override
  String profileCount(int count) => 'VPNs: $count';

  @override
  String until(String date) => 'until $date';

  @override
  String get refresh => 'Refresh';

  @override
  String get rename => 'Rename';

  @override
  String updated(int count) => 'Updated, VPNs: $count';

  @override
  String deleteQuestion(String name) => 'Delete "$name"?';

  @override
  String get addConfig => 'Add a config';

  @override
  String get haveConfig => 'I already have a config';

  @override
  String get importHint =>
      'A vless://, hysteria2://, vmess://, trojan://, ss:// or wireguard:// link, a subscription or an Xray config.';

  @override
  String get paste => 'Paste';

  @override
  String get scan => 'Scan QR';

  @override
  String get fromImage => 'QR image';

  @override
  String get fromFile => 'File';

  @override
  String get linkOrConfig => 'Link or config';

  @override
  String get notRecognized => 'This does not look like a VPN link or config.';

  @override
  String get httpsOnly =>
      'Subscriptions work only over https:// — over http:// anyone on the way could read or replace your configs.';

  @override
  String get isSubscription => 'This is a subscription. Kitsune will load its list and keep it up to date.';

  @override
  String found(int count, int skipped) => 'VPNs found: $count, not recognized: $skipped';

  @override
  String get name => 'Name';

  @override
  String get foreignWarning =>
      'If this is not your server, its owner can see which sites you connect to. Kitsune cannot audit it.';

  @override
  String get addAndConnect => 'Add and connect';

  @override
  String get onlyAdd => 'Only add';

  @override
  String get enterByHand => 'Enter by hand';

  @override
  String get nothingRead => 'Nothing was read';

  @override
  String added(int count) => 'Added: $count';

  @override
  String get address => 'Address';

  @override
  String get latency => 'Latency';

  @override
  String get latencyHint => 'Tap to measure a request through this server';

  @override
  String get useInSwap => 'Use in Swap';

  @override
  String get useInSwapHint => 'Kitsune may move here if the main VPN fails';

  @override
  String get via => 'Connect through';

  @override
  String get viaHint => 'A chain: this server sees another one instead of you';

  @override
  String get directly => 'Directly';

  @override
  String get link => 'Link';

  @override
  String get copyFullConfig => 'Copy the Xray config';

  @override
  String get ownProfile => 'This VPN belongs to your server and changes together with it.';

  @override
  String get edit => 'Edit';

  @override
  String get newProfile => 'New VPN';

  @override
  String get port => 'Port';

  @override
  String get password => 'Password';

  @override
  String get user => 'User name';

  @override
  String get cipher => 'Cipher';

  @override
  String get transport => 'Transport';

  @override
  String get security => 'Security';

  @override
  String get none => 'None';

  @override
  String get path => 'Path';

  @override
  String get privateKey => 'Private key';

  @override
  String get publicKey => 'Public key';

  @override
  String get localAddress => 'Local address';

  @override
  String get obfsPassword => 'Obfuscation password';

  @override
  String get portRange => 'Ports to hop over';

  @override
  String get upMbps => 'Upload limit, Mbit/s';

  @override
  String get downMbps => 'Download limit, Mbit/s';

  @override
  String get certPin => 'Certificate SHA-256';

  @override
  String get certName => 'Certificate name';

  @override
  String get routing => 'Routing and apps';

  @override
  String get whatGoesThrough => 'What goes through the VPN';

  @override
  String get rules => 'My rules';

  @override
  String get rulesHint => 'For single sites, addresses and ports';

  @override
  String get appsPastVpn => 'Apps past the VPN';

  @override
  String get appsThroughVpn => 'Apps through the VPN';

  @override
  String get searchApps => 'Search apps';

  @override
  String get systemApps => 'Show system apps';

  @override
  String get throughVpn => 'Through the VPN';

  @override
  String get pastVpn => 'Directly';

  @override
  String get block => 'Block';

  @override
  String get appsHint =>
      'Banks and public services often reject foreign addresses, so it is handy to keep them past the VPN.';

  @override
  String get noRules => 'No rules yet. They are checked from top to bottom, before the mode; the first match wins.';

  @override
  String get addRule => 'Add a rule';

  @override
  String get domains => 'Sites, one per line';

  @override
  String get ips => 'IP addresses, one per line';

  @override
  String get ruleHint => 'All the filled fields must match. Lists such as geosite:google and geoip:ru work too.';

  @override
  String get settings => 'Settings';

  @override
  String get protection => 'Protection';

  @override
  String get killSwitchText =>
      'If the VPN cannot start or loses the server, the internet stops instead of going directly.';

  @override
  String get blockIpv6 => 'Block IPv6';

  @override
  String get blockIpv6Text => 'So that your address does not leak while the server works over IPv4.';

  @override
  String get blockAds => 'Block ads and trackers';

  @override
  String get blockAdsText => 'Right on the phone, before they reach the tunnel.';

  @override
  String get alwaysOn => 'Always-on VPN in Android';

  @override
  String get alwaysOnText =>
      'Opens the system settings. "Block connections without VPN" there is the strictest protection.';

  @override
  String get automation => 'Automation';

  @override
  String get swapSettingText => 'Move to a checked VPN when the main one fails, and back.';

  @override
  String get startOnBoot => 'Connect when the phone starts';

  @override
  String get startOnBootText => 'The VPN comes up by itself after a restart.';

  @override
  String get battery => 'Work in the background';

  @override
  String get batteryText => 'Allow Kitsune to ignore battery saving, or some phones will stop the VPN.';

  @override
  String get showSpeed => 'Speed in the notification';

  @override
  String get showSpeedText => 'Shows the download and upload speed in the shade.';

  @override
  String get more => 'More';

  @override
  String get advanced => 'Advanced';

  @override
  String get logs => 'Log';

  @override
  String get backup => 'Backup';

  @override
  String get saveBackup => 'Save to a file';

  @override
  String get saveBackupText => 'Your VPNs and settings. The file contains access keys: do not share it.';

  @override
  String get restoreBackup => 'Restore from a file';

  @override
  String get restoreQuestion => 'Replace the current VPNs and settings with those from the file?';

  @override
  String get replace => 'Replace';

  @override
  String get saved => 'Saved';

  @override
  String get verboseLog => 'Detailed log';

  @override
  String get verboseLogText => 'For troubleshooting. Contains the addresses of visited sites.';

  @override
  String get noLogs => 'The log is empty. It is kept only in memory while the VPN is on.';

  @override
  String get remoteDns => 'DNS through the VPN';

  @override
  String get directDns => 'DNS for direct sites';

  @override
  String get hosts => 'Fixed addresses (hosts)';

  @override
  String get fakeDnsText => 'Speeds up connections, but some apps do not work with it.';

  @override
  String get traffic => 'Traffic';

  @override
  String get fragment => 'Split the handshake';

  @override
  String get fragmentText => 'Helps when the connection is cut by the name of the site.';

  @override
  String get fragmentPackets => 'Packets';

  @override
  String get fragmentLength => 'Piece length';

  @override
  String get fragmentInterval => 'Pause, ms';

  @override
  String get sniffing => 'Recognize sites';

  @override
  String get sniffingText => 'Needed for rules by site and for ad blocking.';

  @override
  String get probeUrl => 'Address for connection checks';

  @override
  String get localProxy => 'Local proxy';

  @override
  String get localProxyText =>
      'SOCKS and HTTP on this phone. Other apps can detect it, so keep it off unless you need it.';

  @override
  String get proxyOnly => 'Proxy only';

  @override
  String get proxyOnlyText => 'Do not take over the traffic of the phone, only open the proxy.';

  @override
  String get shareLan => 'Share with the local network';

  @override
  String get shareLanText => 'Devices in the same Wi-Fi can use the VPN through this phone.';

  @override
  String get proxyLogin => 'Proxy login';

  @override
  String get lists => 'Lists of sites and addresses';

  @override
  String get updateLists => 'Update the lists';

  @override
  String get updateListsText => 'They are behind Smart mode and ad blocking. Used from the next connection.';

  @override
  String get listsUpdated => 'The lists are updated';

  @override
  String get advancedHint => 'The defaults suit almost everyone. Change them only if you know why.';

  @override
  String get errorNoProfiles => 'Add a VPN first.';

  @override
  String get errorNotPrepared =>
      'Android did not allow Kitsune to run a VPN. Agree in the system dialog; if it does not appear, turn off "Always-on VPN" of another app.';

  @override
  String get errorUnavailable => 'This feature is not available on this device.';

  @override
  String get errorNeedsPin =>
      'The link turns off certificate checks, and that is not safe. Ask the server owner for the SHA-256 of the certificate and enter it when editing.';

  @override
  String get errorUnprotected => 'This config does not encrypt the connection to the server, so it cannot be used.';

  @override
  String get errorUnreadable => 'Could not read this. Check the text and try again.';

  @override
  String get errorDownload => 'Could not download. Check the address and the connection.';

  @override
  String get finishSetup => 'Finish setup';

  @override
  String get setupNeeded => 'The VPN is not installed on your server yet';

  @override
  String get connectHere => 'Connect';

  @override
  String get openVpn => 'The VPN is on · open';

  @override
  String get noServersTitle => 'Get your own server';

  @override
  String get noServersText =>
      'Only you use it: nobody else can see where you go, the address is not shared with strangers, and Kitsune sets everything up and keeps an eye on its protection.';

  @override
  String get everythingSummary => 'Everything through the VPN';

  @override
  String seconds(String value) => '$value s';
}
