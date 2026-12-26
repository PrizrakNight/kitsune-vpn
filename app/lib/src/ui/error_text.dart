import 'dart:io';

import '../l10n/app_strings.dart';
import '../services/remote_scripts.dart';
import '../services/security_auditor.dart';
import '../services/ssh_client.dart';
import '../services/vpn_platform.dart';
import 'vpn_format.dart';

/// User-facing text for an error thrown by a service.
String errorText(AppStrings s, Object error) => switch (error) {
  SshException(failure: SshFailure.noNetwork) => s.errNoNetwork,
  SshException(failure: SshFailure.hostNotFound) => s.errHostNotFound,
  SshException(failure: SshFailure.unreachable) => s.errUnreachable,
  SshException(failure: SshFailure.refused) => s.errRefused,
  SshException(failure: SshFailure.sshBlocked) => s.errSshBlocked,
  SshException(failure: SshFailure.noBanner) => s.errNoBanner,
  SshException(failure: SshFailure.sshRefused) => s.errSshRefused,
  SshException(failure: SshFailure.timeout) => s.errTimeout,
  SshException(failure: SshFailure.passwordRejected) => s.errPasswordRejected,
  SshException(failure: SshFailure.authFailed) => s.errAuthFailed,
  SshException(failure: SshFailure.commandTimeout) => s.errCommandTimeout,
  SshException(failure: SshFailure.keyInvalid) => s.errKeyInvalid,
  SshException(failure: SshFailure.hostKeyChanged) => s.errHostKeyChanged,
  SshException(failure: SshFailure.needsRoot) => s.errNeedsRoot,
  SshException(failure: SshFailure.keyRejected) => s.errKeyRejected,
  SshException(failure: SshFailure.connectionLost) => s.errConnectionLost,
  FixNotConfirmedException(:final rollbackInSeconds) => s.accessLost(rollbackInSeconds),
  RemoteScriptException(code: 'name_taken') => s.errNameTaken,
  RemoteScriptException(code: 'busy') => s.errServerBusy,
  RemoteScriptException(code: 'invalid_name') => s.clientNameInvalid,
  VpnException(:final message) => vpnErrorText(s, message),
  FormatException() => s.vpn.errorUnreadable,
  IOException() => s.vpn.errorDownload,
  _ => s.unknownError,
};
