/// Strings of the VPN client; part of the strings of the app.
abstract class VpnStrings {
  const VpnStrings();

  /// Units of traffic from a byte up.
  List<String> get byteUnits;

  /// Menu item that turns automatic updates of a subscription on or off; zero [hours] means off.
  String autoUpdate(int hours);

  // Main screen
  String get connect;
  String get disconnect;
  String get phaseOff;
  String get phaseConnecting;
  String get phaseConnected;
  String get phaseReconnecting;
  String get phaseOffline;
  String get phaseFailed;
  String get offHint;
  String get connectingHint;
  String get offlineHint;
  String get trafficHeld;
  String get download;
  String get upload;
  String get ads;
  String get change;
  String get add;
  String get noProfiles;
  String get noProfilesHint;
  String onReserve(String name);
  String modeTitle(String mode);
  String get modeSmart;
  String get modeSmartRecommended;
  String get modeSmartText;
  String get modeAll;
  String get modeAllText;
  String get modeApps;
  String get modeAppsText;
  String smartSummary(int apps);
  String allSummary(int apps);
  String appsSummary(int apps);
  String milliseconds(int value);
  String get noResponse;
  String megabits(String value);
  String kilobits(String value);

  // Session details
  String get connection;
  String get downloaded;
  String get uploaded;
  String get server;
  String get protocol;
  String get looksLike;
  String get yourAddress;
  String get dns;
  String get dnsInTunnel;
  String get reserve;
  String get noReserve;
  String get whatHappened;
  String returnTo(String name);
  String eventOutage(String name);
  String eventSlow(String name);
  String eventReturn(String name);
  String eventReconnect(String name);
  String eventSelected(String name);
  String eventConnected(String name);
  String eventLost(String name);
  String get eventOffline;

  // Traffic
  String get usage;
  String usagePeriod(int days);
  String get byServer;
  String get byDay;
  String get noUsage;
  String get clearUsage;
  String get clear;
  String get removedServer;

  // Profiles
  String get profiles;
  String get machines;
  String get swapOn;
  String get swapOff;
  String poolCount(int checked, int total);
  String get measure;
  String get measureTcp;
  String get sortByLatency;
  String get removeDuplicates;
  String get removeUnreachable;
  String removed(int count);
  String get search;
  String get listHint;
  String get noProfilesText;
  String get primary;
  String get standby;
  String inSwap(String name);
  String profileCount(int count);
  String until(String date);
  String get refresh;
  String get rename;
  String updated(int count);
  String deleteQuestion(String name);

  // Adding
  String get addConfig;
  String get haveConfig;
  String get importHint;
  String get paste;
  String get scan;
  String get fromImage;
  String get fromFile;
  String get linkOrConfig;
  String get notRecognized;
  String get httpsOnly;
  String get isSubscription;
  String found(int count, int skipped);
  String get name;
  String get foreignWarning;
  String get addAndConnect;
  String get onlyAdd;
  String get enterByHand;
  String get nothingRead;
  String added(int count);

  // One profile
  String get address;
  String get latency;
  String get latencyHint;
  String get useInSwap;
  String get useInSwapHint;
  String get via;
  String get viaHint;
  String get directly;
  String get link;
  String get copyFullConfig;
  String get ownProfile;
  String get edit;
  String get newProfile;
  String get port;
  String get password;
  String get user;
  String get cipher;
  String get transport;
  String get security;
  String get none;
  String get path;
  String get privateKey;
  String get publicKey;
  String get localAddress;
  String get obfsPassword;
  String get portRange;
  String get upMbps;
  String get downMbps;
  String get certPin;
  String get certName;

  // Routing
  String get routing;
  String get whatGoesThrough;
  String get rules;
  String get rulesHint;
  String get appsPastVpn;
  String get appsThroughVpn;
  String get searchApps;
  String get systemApps;
  String get throughVpn;
  String get pastVpn;
  String get block;
  String get appsHint;
  String get noRules;
  String get addRule;
  String get domains;
  String get ips;
  String get ruleHint;

  // Settings
  String get settings;
  String get protection;
  String get killSwitchText;
  String get blockIpv6;
  String get blockIpv6Text;
  String get blockAds;
  String get blockAdsText;
  String get alwaysOn;
  String get alwaysOnText;
  String get automation;
  String get swapSettingText;
  String get startOnBoot;
  String get startOnBootText;
  String get battery;
  String get batteryText;
  String get showSpeed;
  String get showSpeedText;
  String get more;
  String get advanced;
  String get logs;
  String get backup;
  String get saveBackup;
  String get saveBackupText;
  String get restoreBackup;
  String get restoreQuestion;
  String get replace;
  String get saved;
  String get verboseLog;
  String get verboseLogText;
  String get noLogs;

  // Advanced settings
  String get remoteDns;
  String get directDns;
  String get hosts;
  String get fakeDnsText;
  String get traffic;
  String get fragment;
  String get fragmentText;
  String get fragmentPackets;
  String get fragmentLength;
  String get fragmentInterval;
  String get sniffing;
  String get sniffingText;
  String get probeUrl;
  String get localProxy;
  String get localProxyText;
  String get proxyOnly;
  String get proxyOnlyText;
  String get shareLan;
  String get shareLanText;
  String get proxyLogin;
  String get lists;
  String get updateLists;
  String get updateListsText;
  String get listsUpdated;
  String get advancedHint;

  // Errors
  String get errorNoProfiles;
  String get errorNotPrepared;
  String get errorUnavailable;
  String get errorNeedsPin;
  String get errorUnprotected;
  String get errorUnreadable;
  String get errorDownload;

  // First steps
  String get finishSetup;
  String get setupNeeded;
  String get connectHere;
  String get openVpn;
  String get noServersTitle;
  String get noServersText;
  String get everythingSummary;
  String seconds(String value);
}
