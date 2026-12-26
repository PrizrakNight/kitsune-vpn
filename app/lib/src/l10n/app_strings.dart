import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../services/connection_probe.dart';
import 'strings_en.dart';
import 'strings_ru.dart';
import 'vpn_strings.dart';

/// User-facing strings. Every supported language implements all members.
abstract class AppStrings {
  const AppStrings();

  static const List<Locale> supportedLocales = [Locale('en'), Locale('ru')];

  static const LocalizationsDelegate<AppStrings> delegate = _AppStringsDelegate();

  /// Returns the strings for the closest enclosing [Localizations].
  static AppStrings of(BuildContext context) => Localizations.of<AppStrings>(context, AppStrings) ?? const EnStrings();

  /// Replaces `{name}` placeholders in [template] with values from [args].
  static String format(String template, Map<String, Object?> args) =>
      template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => '${args[m.group(1)] ?? m.group(0)}');

  /// Strings of the VPN client.
  VpnStrings get vpn;

  // General
  String get appName => 'Kitsune';
  String get tagline;
  String get cancel;
  String get save;
  String get done;
  String get retry;
  String get skip;
  String get next;
  String get close;
  String get copy;
  String get copied;
  String get delete;
  String get notSet;
  String get auto;
  String get always;
  String get unknownError;

  // Onboarding
  String get onboardingTitle;
  String get onboardingSubtitle;
  String get featureOwnServerTitle;
  String get featureOwnServerText;
  String get featureNoLogsTitle;
  String get featureNoLogsText;
  String get featureKeysTitle;
  String get featureKeysText;
  String get addFirstServer;
  String get whichVps;
  String get vpsTipsTitle;
  List<String> get vpsTips;

  // Home
  String get privacy;
  String serverCount(int count);
  String serverSummary(int ready, int pending);
  String get chipNoLogs;
  String get chipDoh;
  String get chipKeysLocal;
  String get servers;
  String get addServer;
  String get showAddresses;
  String get hideAddresses;
  String get statusReady;
  String get statusInstalling;
  String get statusNotInstalled;
  String get statusFailed;
  String get open;
  String get copyConfig;
  String get continueSetup;
  String securityScore(int score);

  // Add server
  String get newServer;
  String get stepAccess;
  String get hostLabel;
  String get portLabel;
  String get userLabel;
  String get signInMethod;
  String get methodPassword;
  String get methodKey;
  String get passwordLabel;
  String get passwordNote;
  String get privateKeyLabel;
  String get privateKeyHint;
  String get pasteFromClipboard;
  String get passphraseLabel;
  String get keyNote;
  String get checkAndContinue;
  String get connecting;
  String get installingAccessKey;
  String get verifyingKey;
  String get fieldRequired;
  String get invalidPort;

  // SSH errors
  String get errNoNetwork;
  String get errHostNotFound;
  String get errRefused;
  String get errSshBlocked;
  String get errNoBanner;
  String get errSshRefused;
  String get errPasswordRejected;
  String get errCommandTimeout;
  String get errUnreachable;
  String get errTimeout;
  String get errAuthFailed;
  String get errKeyInvalid;
  String get errHostKeyChanged;
  String get errNeedsRoot;
  String get errKeyRejected;
  String get errConnectionLost;

  // Install options
  String get options;
  String get stepOptions;
  String get recommendedBanner;
  String get sectionCamouflage;
  String get ownDomain;
  String get ownDomainHint;
  String get domainLabel;
  String get emailLabel;
  String get domainDialogNote;
  String get camouflageSite;
  String get camouflageSiteHint;
  String get camouflageDialogNote;
  String get sectionProtocols;
  String get protocolMain;
  String get protocolMainHint;
  String get hysteria;
  String get hysteriaHint;
  String get obfuscation;
  String get obfuscationHint;
  String get sectionProtection;
  String get firewall;
  String get firewallHint;
  String get adblock;
  String get adblockHint;
  String get keyOnly;
  String get keyOnlyHint;
  String get sectionChecks;
  String get testSites;
  String get testSitesHint;
  String get testSitesDialogNote;
  String get installVpn;

  // Installation
  String get installing;
  String stepOf(int index, int total);
  String get minimizeNote;
  String get detailedLog;
  String get minimize;
  String get stepFailed;
  String stepsSaved(int count);
  String get retryStep;
  String get skipStep;
  String get fullLog;
  String get optionalStep;
  String get reconnecting;
  String get installerStopped;
  String connectStage(ConnectStage stage);
  String connectStageName(ConnectStage stage);
  String get retryingAutomatically;
  String retryingNow(String stage);
  String get waitingForInstaller;
  String get details;
  String get diagnostics;
  String get diagnosticsNote;
  String get stepTakesLong;
  String get restartInstall;
  String get restartInstallConfirm;
  String get connectionLostTitle;
  String get connectionLostText;
  Map<String, String> get stepTitles;
  Map<String, String> get noteTemplates;

  // Server
  String get clients;
  String get addClient;
  String get noClients;
  String get clientNameLabel;
  String get clientNameHint;
  String get clientNameInvalid;
  String get validity;
  String get validityNever;
  String get validityDay;
  String get validity3Days;
  String get validity30Days;
  String get validityCustom;
  String get create;
  String validUntil(String date);
  String get expired;
  String get pasteHint;
  String get revoke;
  String revokeConfirm(String name);
  String get revoked;
  String get errNameTaken;
  String get errServerBusy;
  String get addDevice;
  String get addDeviceNote;
  String get accessCode;
  String get accessCodeInvalid;
  String get deviceAdded;
  String get serverAdopted;
  String get methodOtherPhone;
  String get otherPhoneNote;
  String get getAccessCode;
  String get accessCodeReady;
  String get share;
  String get connect;
  String get firstClientName;
  String get configFormat;
  String get formatSmart;
  String get formatFull;
  String get formatLink;
  String get formatSmartHint;
  String get formatFullHint;
  String get formatLinkHint;
  String get qrCode;
  String get backupLink;
  String get backupCopied;
  String get noBackup;
  String get reinstall;
  String get deleteServer;
  String get deleteServerConfirm;
  String get checkSecurity;
  String get notInstalledYet;
  Map<String, String> get verifyTemplates;

  // Security
  String get security;
  String get checkedNow;
  String get checkAgain;
  String get auditing;
  String checksDone(int count);
  String get riskLow;
  String get riskMedium;
  String get riskHigh;
  String issuesSummary(int issues, int tips);
  String passedSummary(int count);
  String get needsFixing;
  String get allGood;
  String fixIssues(int count);
  String get nothingToFix;
  String get severityHigh;
  String get severityMid;
  String get severityLow;
  Map<String, String> get areaNames;
  Map<String, String> get checkIssueTitles;
  Map<String, String> get checkIssueDetails;
  Map<String, String> get checkOkTitles;

  // Fix wizard
  String get fixing;
  String issueOf(int index, int total);
  String get whyItMatters;
  String get whatWeDo;
  String get safetyNote;
  String get applyFix;
  String get applying;
  String get verifyingAccess;
  String get nextIssue;
  String get seeResult;
  String accessLost(int seconds);
  Map<String, String> get fixDescriptions;
  Map<String, String> get fixResults;

  // Security result
  String get serverProtected;
  String get serverImproved;
  String scoreChange(int before, int after);
  String get changes;
  String get noChanges;
  String get undo;
  String get undone;
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) => AppStrings.supportedLocales.any((l) => l.languageCode == locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) =>
      SynchronousFuture<AppStrings>(locale.languageCode == 'ru' ? const RuStrings() : const EnStrings());

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}
