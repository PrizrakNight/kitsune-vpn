import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../models/vpn_status.dart';
import '../../state/vpn_store.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../vpn_format.dart';
import 'common.dart';

/// Round button that turns the VPN on and off and shows its phase.
class ConnectButton extends StatefulWidget {
  const ConnectButton({
    super.key,
    required this.phase,
    required this.label,
    required this.onPressed,
    this.icon = Icons.power_settings_new,
  });

  final VpnPhase phase;
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;

  @override
  State<ConnectButton> createState() => _ConnectButtonState();
}

class _ConnectButtonState extends State<ConnectButton> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  bool get _isBusy => widget.phase == VpnPhase.connecting || widget.phase == VpnPhase.reconnecting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate();
  }

  @override
  void didUpdateWidget(ConnectButton old) {
    super.didUpdateWidget(old);
    _animate();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  void _animate() {
    if (_isBusy && !MediaQuery.disableAnimationsOf(context)) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final (ring, core) = switch (widget.phase) {
      VpnPhase.connected => (Palette.success, const Color(0xFF0F5A45)),
      VpnPhase.connecting || VpnPhase.reconnecting => (Palette.glow, const Color(0xFF6E1D72)),
      VpnPhase.offline => (Palette.warning, const Color(0xFF4A3A14)),
      VpnPhase.failed => (Palette.danger, Palette.dangerSurface),
      VpnPhase.off => (Palette.glow, Palette.accent),
    };
    return SizedBox.square(
      dimension: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [ring.withValues(alpha: 0.26), ring.withValues(alpha: 0)],
                  stops: const [0, 0.7],
                ),
              ),
            ),
          ),
          if (_isBusy)
            Positioned.fill(
              child: ScaleTransition(
                scale: _pulse.drive(Tween(begin: 0.8, end: 1)),
                child: FadeTransition(
                  opacity: _pulse.drive(Tween(begin: 0.9, end: 0)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: ring, width: 2),
                    ),
                  ),
                ),
              ),
            ),
          Material(
            color: core,
            shape: CircleBorder(side: BorderSide(color: ring, width: 2)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onPressed,
              child: SizedBox.square(
                dimension: 168,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(widget.icon, size: 52, color: Colors.white),
                    const SizedBox(height: 8),
                    Text(
                      widget.label.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small tile with a caption and a value.
class MetricTile extends StatelessWidget {
  const MetricTile({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => KCard(
    color: Palette.surfaceRaised,
    radius: 16,
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyles.sectionLabel.copyWith(fontSize: 11, letterSpacing: 0.6),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 22,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, maxLines: 1, style: TextStyles.mono.copyWith(fontSize: 15, color: Palette.text)),
          ),
        ),
      ],
    ),
  );
}

/// Latency of a profile, or a progress indicator while it is measured.
class LatencyLabel extends StatelessWidget {
  const LatencyLabel({super.key, required this.latency, this.isMeasuring = false});

  final int? latency;
  final bool isMeasuring;

  @override
  Widget build(BuildContext context) {
    if (isMeasuring) return const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2));
    final value = latency;
    if (value == null) return const SizedBox.shrink();
    final s = AppStrings.of(context);
    return Text(
      value < 0 ? s.vpn.noResponse : s.vpn.milliseconds(value),
      style: TextStyles.mono.copyWith(fontSize: 12, color: toneForLatency(value).foreground),
    );
  }
}

/// Download and upload speed over the last minute.
class SpeedGraph extends StatelessWidget {
  const SpeedGraph({super.key, required this.samples});

  final List<SpeedSample> samples;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: const Size.fromHeight(96), painter: _SpeedPainter([...samples])),
  );
}

class _SpeedPainter extends CustomPainter {
  const _SpeedPainter(this.samples);

  /// Peak shown while there is almost no traffic, so that noise does not look like a load.
  static const int _minimumPeak = 32 * 1024;

  final List<SpeedSample> samples;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = Palette.divider;
    for (final part in const [0.25, 0.5, 0.75, 1.0]) {
      canvas.drawLine(Offset(0, size.height * part), Offset(size.width, size.height * part), grid);
    }
    if (samples.length < 2) return;
    final peak = samples.fold(_minimumPeak, (top, x) => math.max(top, math.max(x.down, x.up)));
    _draw(canvas, size, [for (final x in samples) x.up / peak], Palette.textFaint, filled: false);
    _draw(canvas, size, [for (final x in samples) x.down / peak], Palette.glow, filled: true);
  }

  void _draw(Canvas canvas, Size size, List<double> values, Color color, {required bool filled}) {
    final step = size.width / (VpnStore.historyLength - 1);
    final start = size.width - step * (values.length - 1);
    final path = Path();
    for (final (i, value) in values.indexed) {
      final point = Offset(start + i * step, size.height * (1 - value * 0.94));
      i == 0 ? path.moveTo(point.dx, point.dy) : path.lineTo(point.dx, point.dy);
    }
    if (filled) {
      final area = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(start, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_SpeedPainter old) => true;
}

/// Card with a radio mark, a title and an explanation.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({super.key, required this.title, required this.text, required this.selected, required this.onTap});

  final String title;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? Palette.infoSurface : Palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: selected ? Palette.accent : Palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 20,
                color: selected ? Palette.glow : Palette.textFaint,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Palette.text),
                    ),
                    const SizedBox(height: 3),
                    Text(text, style: TextStyles.caption),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Asks to confirm an action that cannot be undone.
Future<bool> confirm(BuildContext context, {required String title, required String action}) async {
  final s = AppStrings.of(context);
  final agreed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: TextStyles.cardTitle),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(s.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action, style: const TextStyle(color: Palette.danger)),
        ),
      ],
    ),
  );
  return agreed ?? false;
}

/// Asks for a line of text; returns `null` if the user cancels.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  int maxLines = 1,
}) async {
  final controller = TextEditingController(text: initial);
  final s = AppStrings.of(context);
  final text = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: TextStyles.cardTitle),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: maxLines,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(s.cancel)),
        TextButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(s.save)),
      ],
    ),
  );
  controller.dispose();
  return text;
}
