import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/kitsune_theme.dart';
import '../../theme/palette.dart';

/// Rounded surface used for grouped content.
class KCard extends StatelessWidget {
  const KCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 22, this.color});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color ?? Palette.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Palette.border),
    ),
    child: Padding(padding: padding, child: child),
  );
}

/// Uppercase caption above a group of controls.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 2),
    child: Text(text.toUpperCase(), style: TextStyles.sectionLabel),
  );
}

/// Visual tone of status elements.
enum Tone { success, warning, danger, accent, neutral }

extension ToneColors on Tone {
  Color get foreground => switch (this) {
    Tone.success => Palette.successText,
    Tone.warning => Palette.warningText,
    Tone.danger => Palette.dangerText,
    Tone.accent => Palette.accentSoft,
    Tone.neutral => Palette.textMuted,
  };

  Color get dot => switch (this) {
    Tone.success => Palette.success,
    Tone.warning => Palette.warning,
    Tone.danger => Palette.danger,
    Tone.accent => Palette.glow,
    Tone.neutral => Palette.textFaint,
  };

  Color get background => switch (this) {
    Tone.success => Palette.successSurface,
    Tone.warning => Palette.warningSurface,
    Tone.danger => Palette.dangerSurface,
    Tone.accent => Palette.plumSelected,
    Tone.neutral => Palette.surfaceMuted,
  };
}

/// Tone that matches a security [score] from 0 to 100.
Tone toneForScore(int score) => score >= 85
    ? Tone.success
    : score >= 60
    ? Tone.warning
    : Tone.danger;

/// Small rounded label with an optional status dot.
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.tone, this.dot = true});

  final String label;
  final Tone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: tone.background, borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot) ...[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: tone.dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: tone.foreground),
          ),
        ),
      ],
    ),
  );
}

/// Compact tag such as a protocol name.
class TagChip extends StatelessWidget {
  const TagChip(this.label, {super.key, this.highlighted = false});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: highlighted ? Palette.plumSelected : Palette.surfaceMuted,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(label, style: TextStyle(fontSize: 12, color: highlighted ? Palette.accentSoft : Palette.textSecondary)),
  );
}

/// Accent-tinted note with a leading icon.
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.text, this.icon = Icons.shield_outlined, this.tone = Tone.accent});

  final String text;
  final IconData icon;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final accent = tone == Tone.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent ? Palette.infoSurface : tone.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent ? Palette.infoBorder : tone.dot.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: accent ? Palette.link : tone.dot),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, height: 1.45, color: accent ? Palette.accentSoft : tone.foreground),
            ),
          ),
        ],
      ),
    );
  }
}

/// Square icon button framed like the mockups.
class FramedIconButton extends StatelessWidget {
  const FramedIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Palette.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: Palette.textSecondary)),
      ),
    ),
  );
}

/// Screen header with a back button, a title and an optional subtitle.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.leadingIcon = Icons.arrow_back_ios_new,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final IconData leadingIcon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      FramedIconButton(
        icon: leadingIcon,
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyles.title),
            if (subtitle != null) Text(subtitle!, style: TextStyles.caption, overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
      ?trailing,
    ],
  );
}

/// Thin segmented progress bar for multi-step flows.
class StepBar extends StatelessWidget {
  const StepBar({super.key, required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < colors.length; i++) ...[
        if (i > 0) const SizedBox(width: 6),
        Expanded(
          child: Container(
            height: 4,
            decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(999)),
          ),
        ),
      ],
    ],
  );
}

/// Pill-shaped single-choice selector.
class SegmentedPicker<T> extends StatelessWidget {
  const SegmentedPicker({
    super.key,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Palette.surface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Palette.border),
    ),
    child: Row(
      children: [
        for (final value in values)
          Expanded(
            child: Semantics(
              selected: value == selected,
              button: true,
              child: Material(
                color: value == selected ? Palette.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onChanged(value),
                  child: SizedBox(
                    height: 44,
                    child: Center(
                      child: Text(
                        labelOf(value),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: value == selected ? Colors.white : Palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// List row with a title, a subtitle and a trailing widget.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.title, this.subtitle, this.trailing, this.onTap});

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: Palette.text),
                ),
                if (subtitle != null) ...[const SizedBox(height: 3), Text(subtitle!, style: TextStyles.caption)],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    ),
  );
}

/// [SettingRow] with a switch.
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, this.subtitle, required this.value, required this.onChanged});

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SettingRow(
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    ),
  );
}

/// [SettingRow] that shows a value and a chevron.
class ValueRow extends StatelessWidget {
  const ValueRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onTap,
    this.highlight = false,
  });

  final String title;
  final String? subtitle;
  final String value;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) => SettingRow(
    title: title,
    subtitle: subtitle,
    onTap: onTap,
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 120),
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: highlight ? Palette.link : Palette.textMuted),
          ),
        ),
        const Icon(Icons.chevron_right, size: 18, color: Palette.textMuted),
      ],
    ),
  );
}

/// Card that separates its rows with dividers.
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Palette.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: Palette.divider),
            children[i],
          ],
        ],
      ),
    ),
  );
}

/// Bottom action area pinned above the system navigation bar.
class BottomActions extends StatelessWidget {
  const BottomActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Palette.background,
      border: Border(top: BorderSide(color: Palette.divider)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 10), children[i]],
        ],
      ),
    ),
  );
}

/// Shows a short confirmation at the bottom of the screen.
void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Pushes [screen], or replaces the current route when [replace] is set.
void openScreen(BuildContext context, Widget screen, {bool replace = false}) {
  final route = MaterialPageRoute<void>(builder: (_) => screen);
  final navigator = Navigator.of(context);
  unawaited(replace ? navigator.pushReplacement(route) : navigator.push(route));
}

/// Fades and slides [child] in once, when it first appears.
class AppearIn extends StatelessWidget {
  const AppearIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 380),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(offset: Offset(0, 14 * (1 - value)), child: child),
    ),
  );
}
