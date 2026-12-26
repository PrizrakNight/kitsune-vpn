import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../l10n/server_text.dart';
import '../../models/install_event.dart';
import '../../models/install_options.dart';
import '../../models/server.dart';
import '../../models/server_message.dart';
import '../../services/installer.dart';
import '../../services/server_access.dart';
import '../../services/ssh_client.dart';
import '../../state/server_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../../util/platform_bridge.dart';
import '../error_text.dart';
import '../widgets/common.dart';
import '../widgets/diagnostics.dart';
import '../widgets/visuals.dart';
import 'server_screen.dart';

/// Runs the installer on a server and shows its progress.
class InstallScreen extends StatefulWidget {
  const InstallScreen({
    super.key,
    required this.serverId,
    this.attach = false,
    this.access = const ServerAccess(),
    this.installer = const Installer(),
  });

  final String serverId;

  /// Follow an installation that is already running instead of starting one.
  final bool attach;
  final ServerAccess access;
  final Installer installer;

  @override
  State<InstallScreen> createState() => _InstallScreenState();
}

class _StepRow {
  _StepRow(this.id, this.title);

  final String id;
  String title;
  StepStatus status = StepStatus.pending;
  int? seconds;
}

class _InstallScreenState extends State<InstallScreen> with WidgetsBindingObserver {
  static const int _maxLogLines = 300;

  final Stopwatch _clock = Stopwatch();
  final List<String> _log = [];
  final Set<String> _skipSteps = {};
  List<_StepRow> _steps = [];
  Timer? _ticker;
  SshConnection? _connection;
  StreamSubscription<InstallEvent>? _subscription;

  String _activity = '';
  StepFailed? _failure;
  String? _connectionError;
  Object? _lastError;

  /// Progress of opening the SSH connection, shown until installer events arrive.
  ConnectStage? _connectStage;
  bool _connecting = false;
  bool _finished = false;
  bool _installerStopped = false;

  /// When the installer last showed any sign of progress: a new step or a new log line.
  DateTime? _lastProgressAt;
  static const Duration _stuckAfter = Duration(minutes: 3);

  /// Set while waiting to re-attach to an installer that keeps running on the server.
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;

  Server? get _server => StoreScope.read(context).byId(widget.serverId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _clock.isRunning) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _run(start: !widget.attach));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reconnectTimer?.cancel();
    unawaited(stopBackgroundTask());
    _ticker?.cancel();
    unawaited(_subscription?.cancel());
    _connection?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _reconnectTimer != null) {
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      unawaited(_run(start: false, keepError: true));
    }
  }

  List<_StepRow> _expectedSteps(InstallOptions options) {
    final s = AppStrings.of(context);
    final ids = [
      'step_preflight',
      'step_packages',
      'step_network',
      'step_xray_install',
      'step_secrets',
      if (options.domain.isNotEmpty) 'step_site',
      'step_xray_config',
      if (options.hysteria) 'step_hysteria',
      if (options.firewall) 'step_firewall',
      'step_hardening',
      'step_links',
      'step_verify',
    ];
    return [for (final id in ids) _StepRow(id, s.stepTitle(id, id))];
  }

  /// Starts or re-attaches to the installer. With [keepError], the last connection error
  /// stays on screen until the new attempt connects, so it can still be read. With [resume],
  /// a started installer continues after the steps that are already done.
  Future<void> _run({required bool start, bool resume = false, bool keepError = false}) async {
    final server = _server;
    if (server == null) return;
    final store = StoreScope.read(context);
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    setState(() {
      _steps = _expectedSteps(server.options);
      _failure = null;
      if (!keepError) {
        _connectionError = null;
        _lastError = null;
      }
      _connectStage = null;
      _installerStopped = false;
      _activity = '';
      _log.clear();
    });
    _clock
      ..reset()
      ..start();
    final previous = _subscription;
    _subscription = null;
    _connection?.close();
    _connection = null;
    unawaited(previous?.cancel());

    try {
      _connecting = true;
      final connection = await widget.access.connect(
        server,
        onStage: (stage) {
          if (!mounted) return;
          setState(() {
            _connectStage = stage;
            if (stage == ConnectStage.ready) {
              _connecting = false;
              _connectionError = null;
              _lastError = null;
            }
          });
        },
      );
      _connection = connection;
      if (start) {
        await store.put(server.copyWith(status: ServerStatus.installing));
        await widget.installer.start(
          connection,
          options: server.options,
          sshPort: server.port,
          resume: resume,
          skipSteps: _skipSteps,
        );
      }
      _subscription = widget.installer
          .follow(connection)
          .listen(_onEvent, onError: (Object e) => _onConnectionError(e));
      _updateNotification();
    } on Object catch (e) {
      _onConnectionError(e);
    }
  }

  /// Shows [error]; while the installer may still be running, keeps re-attaching to it.
  void _onConnectionError(Object error) {
    _connecting = false;
    if (!mounted) return;
    _clock.stop();
    setState(() {
      _lastError = error;
      _connectionError = errorText(AppStrings.of(context), error);
    });
    final transient = error is SshException && error.isTransient;
    if (!transient) {
      unawaited(stopBackgroundTask());
      return;
    }
    final penalised = error.failure == SshFailure.sshRefused;
    final delays = penalised ? const [90, 180, 300, 600] : const [2, 4, 8, 15, 30];
    final seconds = delays[_reconnectAttempts.clamp(0, delays.length - 1)];
    _reconnectAttempts++;
    _reconnectTimer = Timer(Duration(seconds: seconds), () => _run(start: false, keepError: true));
  }

  /// Mirrors the current step in the notification shown while the app is in the background.
  void _updateNotification() {
    if (!mounted || _finished || _failure != null) return;
    final s = AppStrings.of(context);
    final total = _steps.length;
    final current = _steps.where((r) => r.status == StepStatus.running).firstOrNull;
    final done = _steps.where((r) => r.status == StepStatus.done || r.status == StepStatus.skipped).length;
    unawaited(
      showBackgroundTask(
        title: '${s.installing} · ${_server?.displayName ?? ''}',
        text: current == null ? s.connecting : '${s.stepOf(_steps.indexOf(current) + 1, total)} · ${current.title}',
        progress: total == 0 ? null : done / total,
      ),
    );
  }

  _StepRow _rowFor(String id, String title) {
    for (final row in _steps) {
      if (row.id == id) return row;
    }
    final row = _StepRow(id, title);
    _steps.add(row);
    return row;
  }

  Future<void> _onEvent(InstallEvent event) async {
    if (!mounted) return;
    final s = AppStrings.of(context);
    final store = StoreScope.read(context);
    switch (event) {
      case StepStarted(:final id, :final title):
        _reconnectAttempts = 0;
        _lastProgressAt = DateTime.now();
        setState(() {
          _rowFor(id, s.stepTitle(id, title)).status = StepStatus.running;
          _activity = '';
        });
        _updateNotification();
      case StepActivity(:final text):
        _lastProgressAt = DateTime.now();
        setState(() {
          _activity = text;
          _log.add(text);
          if (_log.length > _maxLogLines) _log.removeAt(0);
        });
      case StepFinished(:final id, :final seconds):
        setState(() {
          _rowFor(id, id)
            ..status = StepStatus.done
            ..seconds = seconds;
        });
      case StepSkipped(:final id):
        setState(() => _rowFor(id, id).status = StepStatus.skipped);
      case StepFailed(:final id):
        _clock.stop();
        setState(() {
          _rowFor(id, id).status = StepStatus.failed;
          _failure = event;
        });
        unawaited(stopBackgroundTask());
        final server = _server;
        if (server != null) await store.put(server.copyWith(status: ServerStatus.failed));
      case InstallResult(:final summary):
        final server = _server;
        if (server != null) {
          await store.put(server.copyWith(summary: ServerSummary.fromJson(summary)));
        }
      case InstallFinished():
        _clock.stop();
        final server = _server;
        if (server != null) await store.put(server.copyWith(status: ServerStatus.ready));
        if (!mounted) return;
        setState(() => _finished = true);
        unawaited(stopBackgroundTask());
        openScreen(context, ServerScreen(serverId: widget.serverId), replace: true);
      case InstallInterrupted():
        if (_failure == null && !_finished) {
          _clock.stop();
          unawaited(stopBackgroundTask());
          setState(() {
            _installerStopped = true;
            _connectionError = s.installerStopped;
          });
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final server = StoreScope.of(context).byId(widget.serverId);
    final reveal = StoreScope.of(context).revealAddresses;
    final done = _steps.where((r) => r.status == StepStatus.done || r.status == StepStatus.skipped).length;
    final total = _steps.length;
    final current = _steps.where((r) => r.status == StepStatus.running).firstOrNull;
    final elapsed = _clock.elapsed;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.installing, style: TextStyles.title),
                      Text(
                        '${server?.displayName ?? ''} · ${maskAddress(server?.host ?? '', reveal: reveal)}',
                        style: TextStyles.mono.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: '${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}',
                  tone: Tone.neutral,
                  dot: false,
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_failure != null)
              _FailureCard(failure: _failure!, stepTitle: _steps.firstWhere((r) => r.id == _failure!.id).title)
            else if (_connectionError != null) ...[
              InfoBanner(
                text: switch (_reconnectTimer) {
                  _ when _attemptRunning =>
                    '$_connectionError\n\n${s.retryingNow(s.connectStage(_connectStage ?? ConnectStage.resolve))}',
                  null => _connectionError!,
                  _ => '$_connectionError ${s.retryingAutomatically}',
                },
                icon: _reconnectTimer != null ? Icons.wifi_off : Icons.error_outline,
                tone: Tone.warning,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: DiagnosticsButton(error: _lastError),
              ),
            ] else
              _ProgressCard(
                done: done,
                total: total,
                title:
                    current?.title ??
                    (_finished
                        ? s.done
                        : _connectStage == ConnectStage.ready
                        ? s.waitingForInstaller
                        : s.connectStage(_connectStage ?? ConnectStage.resolve)),
                stepLabel: current == null ? '' : s.stepOf(_steps.indexOf(current) + 1, total),
                activity: _activity,
              ),
            const SizedBox(height: 16),
            KCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  for (final row in _steps)
                    SizedBox(
                      height: 38,
                      child: Row(
                        children: [
                          StepMarker(row.status),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              row.title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: row.status == StepStatus.running ? FontWeight.w600 : FontWeight.w400,
                                color: row.status == StepStatus.pending ? Palette.textFaint : Palette.text,
                              ),
                            ),
                          ),
                          if (row.seconds != null) Text(s.vpn.seconds('${row.seconds}'), style: TextStyles.caption),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (_failure == null && _connectionError == null) ...[
              const SizedBox(height: 14),
              Text(s.minimizeNote, textAlign: TextAlign.center, style: TextStyles.caption),
              if (_isStuck) ...[
                const SizedBox(height: 14),
                InfoBanner(text: s.stepTakesLong, icon: Icons.hourglass_bottom, tone: Tone.warning),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _confirmRestart,
                  icon: const Icon(Icons.restart_alt),
                  label: Text(s.restartInstall),
                ),
              ],
            ],
          ],
        ),
      ),
      bottomNavigationBar: BottomActions(children: _actions(s, done)),
    );
  }

  /// Whether an automatic retry is connecting right now while the last error is still shown.
  bool get _attemptRunning => _lastError != null && _connecting;

  bool get _isStuck {
    final started = _lastProgressAt;
    return started != null &&
        !_finished &&
        _steps.any((r) => r.status == StepStatus.running) &&
        DateTime.now().difference(started) > _stuckAfter;
  }

  Future<void> _confirmRestart() async {
    final s = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.restartInstall, style: TextStyles.title),
        content: Text(s.restartInstallConfirm, style: TextStyles.body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(s.restartInstall)),
        ],
      ),
    );
    if (confirmed == true && mounted) await _run(start: true);
  }

  List<Widget> _actions(AppStrings s, int done) {
    final failure = _failure;
    if (failure != null) {
      return [
        Text(s.stepsSaved(done), textAlign: TextAlign.center, style: TextStyles.caption),
        FilledButton.icon(
          onPressed: () => _run(start: true, resume: true),
          icon: const Icon(Icons.refresh),
          label: Text(s.retryStep),
        ),
        Row(
          children: [
            if (failure.skippable) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    _skipSteps.add(failure.id);
                    _run(start: true, resume: true);
                  },
                  child: Text(s.skipStep),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: OutlinedButton(onPressed: () => _showLog(failure.log), child: Text(s.fullLog)),
            ),
          ],
        ),
        TextButton(onPressed: _confirmRestart, child: Text(s.restartInstall)),
      ];
    }
    if (_installerStopped) {
      return [
        FilledButton.icon(
          onPressed: () => _run(start: true, resume: true),
          icon: const Icon(Icons.refresh),
          label: Text(s.retryStep),
        ),
      ];
    }
    if (_connectionError != null) {
      return [
        FilledButton.icon(onPressed: () => _run(start: false), icon: const Icon(Icons.sync), label: Text(s.retry)),
      ];
    }
    return [
      Row(
        children: [
          Expanded(
            child: OutlinedButton(onPressed: () => _showLog(_log), child: Text(s.detailedLog)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(onPressed: () => Navigator.of(context).maybePop(), child: Text(s.minimize)),
          ),
        ],
      ),
    ];
  }

  void _showLog(List<String> lines) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.6,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                SelectableText(
                  lines.isEmpty ? '—' : lines.join('\n'),
                  style: TextStyles.mono.copyWith(fontSize: 11.5, height: 1.5, color: Palette.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.done,
    required this.total,
    required this.title,
    required this.stepLabel,
    required this.activity,
  });

  final int done;
  final int total;
  final String title;
  final String stepLabel;
  final String activity;

  @override
  Widget build(BuildContext context) {
    final progress = total == 0 ? 0.0 : done / total;
    return KCard(
      color: Palette.surfaceRaised,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          ScoreRing(value: progress, color: Palette.accent, label: '${(progress * 100).round()}%'),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stepLabel.isNotEmpty) Text(stepLabel, style: TextStyles.caption),
                const SizedBox(height: 4),
                Text(title, style: TextStyles.cardTitle),
                if (activity.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(color: Palette.infoSurface, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      '› $activity',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyles.mono.copyWith(fontSize: 12, color: Palette.link),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FailureCard extends StatelessWidget {
  const _FailureCard({required this.failure, required this.stepTitle});

  final StepFailed failure;
  final String stepTitle;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final error = failure.error;
    final warnings = failure.notes.where((n) => n.level == MessageLevel.warn);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1016),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF4A2230)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Palette.dangerSurface, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.error_outline, color: Palette.danger),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stepTitle, style: TextStyles.cardTitle),
                    Text(failure.skippable ? s.optionalStep : s.stepFailed, style: TextStyles.caption),
                  ],
                ),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 14),
            Text(s.note(error), style: TextStyles.body.copyWith(color: Palette.text)),
          ],
          for (final warning in warnings) ...[
            const SizedBox(height: 8),
            Text(s.note(warning), style: TextStyles.caption.copyWith(color: Palette.warningText)),
          ],
          if (failure.log.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF0E0A10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF2E1A22)),
              ),
              child: Text(
                failure.log.skip(failure.log.length > 6 ? failure.log.length - 6 : 0).join('\n'),
                style: TextStyles.mono.copyWith(fontSize: 11, height: 1.5, color: const Color(0xFFC9B5BB)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
