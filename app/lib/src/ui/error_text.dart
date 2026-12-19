import '../l10n/app_strings.dart';
import '../services/security_auditor.dart';
import '../services/ssh_client.dart';

/// User-facing text for an error thrown by the SSH layer.
String errorText(AppStrings s, Object error) => switch (error) {
  SshException(failure: SshFailure.unreachable) => s.errUnreachable,
  SshException(failure: SshFailure.timeout) => s.errTimeout,
  SshException(failure: SshFailure.authFailed) => s.errAuthFailed,
  SshException(failure: SshFailure.keyInvalid) => s.errKeyInvalid,
  SshException(failure: SshFailure.hostKeyChanged) => s.errHostKeyChanged,
  SshException(failure: SshFailure.needsRoot) => s.errNeedsRoot,
  SshException(failure: SshFailure.keyRejected) => s.errKeyRejected,
  SshException(failure: SshFailure.connectionLost) => s.errConnectionLost,
  FixNotConfirmedException(:final rollbackInSeconds) => s.accessLost(rollbackInSeconds),
  _ => s.unknownError,
};
