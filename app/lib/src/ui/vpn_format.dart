import '../l10n/app_strings.dart';
import '../models/vpn_profile.dart';
import '../models/vpn_status.dart';
import 'widgets/common.dart';

/// Formats a speed given in bytes per second.
String formatSpeed(AppStrings s, int bytes) {
  final megabits = bytes * 8 / 1e6;
  return megabits < 1 && bytes > 0
      ? s.vpn.kilobits((bytes * 8 / 1e3).toStringAsFixed(0))
      : s.vpn.megabits(megabits.toStringAsFixed(megabits < 100 ? 1 : 0));
}

/// Formats an amount of traffic.
String formatBytes(AppStrings s, int bytes) {
  final units = s.vpn.byteUnits;
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit > 0 && value < 100 ? 1 : 0)} ${units[unit]}';
}

/// Formats a duration as hh:mm:ss.
String formatDuration(Duration duration) {
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${pad(duration.inHours)}:${pad(duration.inMinutes % 60)}:${pad(duration.inSeconds % 60)}';
}

/// Tone of a latency in milliseconds; negative means that there was no response.
Tone toneForLatency(int latency) => latency < 0
    ? Tone.danger
    : latency < 150
    ? Tone.success
    : latency < 400
    ? Tone.warning
    : Tone.danger;

String phaseText(AppStrings s, VpnPhase phase) => switch (phase) {
  VpnPhase.off => s.vpn.phaseOff,
  VpnPhase.connecting => s.vpn.phaseConnecting,
  VpnPhase.connected => s.vpn.phaseConnected,
  VpnPhase.reconnecting => s.vpn.phaseReconnecting,
  VpnPhase.offline => s.vpn.phaseOffline,
  VpnPhase.failed => s.vpn.phaseFailed,
};

/// Explains an error of the core; unknown ones are shown as they are.
String vpnErrorText(AppStrings s, String error) => switch (error) {
  'no_profiles' => s.vpn.errorNoProfiles,
  'not_prepared' => s.vpn.errorNotPrepared,
  'unavailable' => s.vpn.errorUnavailable,
  final e when e.contains('certificate pin') => s.vpn.errorNeedsPin,
  final e when e.contains('prohibited') => s.vpn.errorUnprotected,
  _ => error,
};

/// Describes an event of a session, or returns `null` for those that need no explanation.
String? eventText(AppStrings s, VpnEvent event, VpnProfile? profile) {
  final name = profile?.name ?? '—';
  return switch (event.kind) {
    'outage' => s.vpn.eventOutage(name),
    'slow' => s.vpn.eventSlow(name),
    'return' => s.vpn.eventReturn(name),
    'reconnect' => s.vpn.eventReconnect(name),
    'selected' => s.vpn.eventSelected(name),
    'connected' => s.vpn.eventConnected(name),
    'reconnecting' => s.vpn.eventLost(name),
    'offline' => s.vpn.eventOffline,
    _ => null,
  };
}
