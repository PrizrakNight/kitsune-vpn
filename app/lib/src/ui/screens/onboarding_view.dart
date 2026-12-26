import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';
import '../widgets/common.dart';
import '../widgets/visuals.dart';
import 'add_server_screen.dart';
import 'vpn/import_screen.dart';

/// First-launch screen shown while no servers are added.
class OnboardingView extends StatelessWidget {
  const OnboardingView({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      body: Stack(
        children: [
          const Positioned(top: 0, left: 0, right: 0, height: 420, child: _ParticleBackdrop()),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              children: [
                const SizedBox(height: 24),
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [BoxShadow(color: Palette.accent.withValues(alpha: 0.45), blurRadius: 40)],
                    ),
                    child: const KitsuneLogo(size: 128),
                  ),
                ),
                const SizedBox(height: 28),
                Center(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 6, 14, 6),
                    decoration: BoxDecoration(
                      color: Palette.background.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Palette.infoBorder),
                    ),
                    child: const Text(
                      'KITSUNE',
                      style: TextStyle(
                        fontFamily: Fonts.display,
                        fontFamilyFallback: Fonts.displayFallback,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 4.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  s.onboardingTitle,
                  textAlign: TextAlign.center,
                  style: TextStyles.headline.copyWith(fontSize: 32, height: 1.1),
                ),
                const SizedBox(height: 10),
                Text(s.onboardingSubtitle, textAlign: TextAlign.center, style: TextStyles.body.copyWith(fontSize: 15)),
                const SizedBox(height: 28),
                _Feature(icon: Icons.dns_outlined, title: s.featureOwnServerTitle, text: s.featureOwnServerText),
                const SizedBox(height: 10),
                _Feature(icon: Icons.visibility_off_outlined, title: s.featureNoLogsTitle, text: s.featureNoLogsText),
                const SizedBox(height: 10),
                _Feature(icon: Icons.key_outlined, title: s.featureKeysTitle, text: s.featureKeysText),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(24, 8, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: () => openScreen(context, const AddServerScreen()),
              icon: const Icon(Icons.add),
              label: Text(s.addFirstServer),
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => openScreen(context, const ImportScreen()), child: Text(s.vpn.haveConfig)),
            TextButton(onPressed: () => _showVpsTips(context), child: Text(s.whichVps)),
          ],
        ),
      ),
    );
  }

  void _showVpsTips(BuildContext context) {
    final s = AppStrings.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.vpsTipsTitle, style: TextStyles.title),
              const SizedBox(height: 12),
              for (final tip in s.vpsTips)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Icon(Icons.circle, size: 6, color: Palette.glow),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(tip, style: TextStyles.body)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => KCard(
    radius: 16,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: Palette.plum, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 18, color: Palette.link),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Palette.text),
              ),
              const SizedBox(height: 2),
              Text(text, style: TextStyles.caption),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Glowing particle band drawn behind the onboarding emblem; particles drift slowly along it.
class _ParticleBackdrop extends StatefulWidget {
  const _ParticleBackdrop();

  @override
  State<_ParticleBackdrop> createState() => _ParticleBackdropState();
}

class _ParticleBackdropState extends State<_ParticleBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(seconds: 90));
  final List<_Particle> _particles = _Particle.generate(900);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _clock.stop();
    } else if (!_clock.isAnimating) {
      unawaited(_clock.repeat());
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(child: CustomPaint(painter: _ParticlePainter(_particles, _clock))),
  );
}

/// One particle of the backdrop, in coordinates relative to the band.
class _Particle {
  const _Particle({
    required this.position,
    required this.spread,
    required this.lift,
    required this.radius,
    required this.speed,
    required this.phase,
  });

  /// Position along the band, 0 to 1.
  final double position;

  /// Offset across the band, as a share of its width.
  final double spread;

  /// Vertical jitter, as a share of the height.
  final double lift;
  final double radius;

  /// Band lengths travelled per animation cycle.
  final double speed;
  final double phase;

  static List<_Particle> generate(int count) {
    final random = math.Random(7);
    return [
      for (var i = 0; i < count; i++)
        _Particle(
          position: random.nextDouble(),
          spread: _gauss(random) * 0.18,
          lift: _gauss(random) * 0.08,
          radius: 0.6 + random.nextDouble() * 1.3,
          speed: 1 + random.nextDouble() * 2,
          phase: random.nextDouble() * math.pi * 2,
        ),
    ];
  }

  static double _gauss(math.Random random) {
    final u = random.nextDouble().clamp(1e-9, 1.0);
    final v = random.nextDouble();
    return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * v);
  }
}

class _ParticlePainter extends CustomPainter {
  _ParticlePainter(this.particles, this.clock) : super(repaint: clock);

  final List<_Particle> particles;
  final Animation<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [Palette.plumSelected.withValues(alpha: 0.9), Palette.background.withValues(alpha: 0)],
      ).createShader(Rect.fromCircle(center: Offset(size.width * 0.62, size.height * 0.42), radius: size.width * 0.7));
    canvas.drawRect(Offset.zero & size, glow);

    final time = clock.value;
    final angle = time * math.pi * 2;
    final dot = Paint();
    for (final p in particles) {
      final t = (p.position + time * p.speed) % 1;
      final x = size.width * (1.15 - t * 0.85);
      final y = size.height * t + p.lift * size.height + math.sin(angle * 3 + p.phase) * 3;
      final spread = p.spread * size.width * (0.3 + t) + math.cos(angle * 2 + p.phase) * 4;
      final distance = (p.spread.abs() / 0.18).clamp(0.0, 1.0);
      final twinkle = 0.75 + 0.25 * math.sin(angle * 8 + p.phase);
      final edgeFade = math.min(1.0, math.min(t, 1 - t) * 12);
      dot.color = Color.lerp(
        Palette.accentSoft,
        Palette.accent,
        distance,
      )!.withValues(alpha: ((0.85 - distance * 0.5) * twinkle * edgeFade).clamp(0.0, 0.85));
      canvas.drawCircle(Offset(x + spread, y), p.radius, dot);
    }

    final fade = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x0007030A), Color(0xD907030A), Palette.background],
        stops: [0.35, 0.75, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, fade);
  }

  @override
  bool shouldRepaint(_ParticlePainter old) => old.particles != particles;
}
