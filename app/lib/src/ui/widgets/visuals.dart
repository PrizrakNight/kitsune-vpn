import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';

/// The Kitsune fox mask.
class FoxLogo extends StatelessWidget {
  const FoxLogo({super.key, this.size = 24, this.color = Palette.glow, this.detailColor = Palette.accentSoft});

  final double size;
  final Color color;
  final Color detailColor;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Kitsune',
    child: CustomPaint(size: Size.square(size), painter: _FoxPainter(color, detailColor)),
  );
}

class _FoxPainter extends CustomPainter {
  _FoxPainter(this.color, this.detailColor);

  final Color color;
  final Color detailColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final outline = Path()
      ..moveTo(3, 3.5)
      ..lineTo(8, 8)
      ..lineTo(16, 8)
      ..lineTo(21, 3.5)
      ..lineTo(19.4, 12.9)
      ..lineTo(12, 21)
      ..lineTo(4.6, 12.9)
      ..close();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawPath(outline, stroke);
    final detail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = detailColor;
    canvas
      ..drawLine(const Offset(8.8, 12.6), const Offset(10.7, 13.7), detail)
      ..drawLine(const Offset(15.2, 12.6), const Offset(13.3, 13.7), detail)
      ..drawLine(const Offset(11.2, 17), const Offset(12.8, 17), detail);
  }

  @override
  bool shouldRepaint(_FoxPainter old) => old.color != color || old.detailColor != detailColor;
}

/// Circular progress ring with a centred label.
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.value, required this.color, required this.label, this.caption, this.size = 92, this.stroke = 8});

  /// Fill fraction from 0 to 1.
  final double value;
  final Color color;
  final String label;
  final String? caption;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _RingPainter(value.clamp(0, 1), color, stroke),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyles.headline.copyWith(fontSize: size * 0.28, height: 1),
            ),
            if (caption != null) Text(caption!, style: TextStyles.caption.copyWith(fontSize: 11)),
          ],
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.stroke);

  final double value;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = Palette.track;
    canvas.drawArc(arcRect, 0, math.pi * 2, false, base);
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(arcRect, -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

/// Renders [data] as a QR code on a white tile.
class QrView extends StatelessWidget {
  const QrView({super.key, required this.data, this.size = 260});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final image = QrImage(
      QrCode(payload: QrPayload.fromString(data), errorCorrectLevel: QrErrorCorrectLevel.low),
    );
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
      child: CustomPaint(painter: _QrPainter(image)),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final count = image.moduleCount;
    final cell = size.width / count;
    final paint = Paint()..color = Colors.black;
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(Rect.fromLTWH(col * cell, row * cell, cell + 0.5, cell + 0.5), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}

/// State marker of an installation step.
enum StepStatus { done, running, pending, failed, skipped }

/// Icon for a [StepStatus].
class StepMarker extends StatelessWidget {
  const StepMarker(this.state, {super.key});

  final StepStatus state;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 22,
    child: switch (state) {
      StepStatus.done => const _Badge(color: Palette.successSurface, icon: Icons.check, iconColor: Palette.success),
      StepStatus.failed => const _Badge(color: Palette.dangerSurface, icon: Icons.close, iconColor: Palette.danger),
      StepStatus.skipped => const _Badge(color: Palette.surfaceMuted, icon: Icons.remove, iconColor: Palette.textFaint),
      StepStatus.running => const Padding(
        padding: EdgeInsets.all(2),
        child: CircularProgressIndicator(strokeWidth: 2.6, color: Palette.glow, backgroundColor: Palette.plum),
      ),
      StepStatus.pending => Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Palette.switchOff, width: 2),
        ),
      ),
    },
  );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.color, required this.icon, required this.iconColor});

  final Color color;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: Icon(icon, size: 13, color: iconColor),
  );
}
