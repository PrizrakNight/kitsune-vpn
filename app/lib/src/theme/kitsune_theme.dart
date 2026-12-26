import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Font families bundled with the app (see `pubspec.yaml`).
abstract final class Fonts {
  static const String body = 'Inter';
  static const String display = 'SpaceGrotesk';

  /// Used for the letters that [display] lacks, such as Cyrillic.
  static const List<String> displayFallback = [body];
  static const String mono = 'JetBrainsMono';
}

/// Text styles shared across screens.
abstract final class TextStyles {
  static const TextStyle title = TextStyle(
    fontFamily: Fonts.display,
    fontFamilyFallback: Fonts.displayFallback,
    fontSize: 22,
    fontWeight: FontWeight.w500,
    color: Palette.text,
  );

  static const TextStyle headline = TextStyle(
    fontFamily: Fonts.display,
    fontFamilyFallback: Fonts.displayFallback,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    color: Palette.text,
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: Fonts.display,
    fontFamilyFallback: Fonts.displayFallback,
    fontSize: 18,
    fontWeight: FontWeight.w500,
    color: Palette.text,
  );

  static const TextStyle body = TextStyle(fontSize: 14, height: 1.45, color: Palette.textSecondary);

  static const TextStyle caption = TextStyle(fontSize: 12, height: 1.35, color: Palette.textMuted);

  static const TextStyle sectionLabel = TextStyle(fontSize: 12, letterSpacing: 1, color: Palette.textMuted);

  static const TextStyle mono = TextStyle(fontFamily: Fonts.mono, fontSize: 13, color: Palette.textMuted);
}

/// Builds the dark Material theme used by the whole app.
ThemeData buildKitsuneTheme() {
  const scheme = ColorScheme.dark(
    primary: Palette.accent,
    onPrimary: Colors.white,
    secondary: Palette.glow,
    onSecondary: Palette.background,
    surface: Palette.surface,
    onSurface: Palette.text,
    error: Palette.danger,
    onError: Palette.background,
    outline: Palette.border,
  );

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Palette.border),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.background,
    fontFamily: Fonts.body,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleTextStyle: TextStyles.title,
      iconTheme: IconThemeData(color: Palette.textSecondary),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Palette.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: const TextStyle(color: Palette.textMuted),
      hintStyle: const TextStyle(color: Palette.textFaint),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(borderSide: const BorderSide(color: Palette.accent, width: 1.5)),
      errorBorder: inputBorder.copyWith(borderSide: const BorderSide(color: Palette.danger)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: Palette.plum,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontFamily: Fonts.body, fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.text,
        backgroundColor: Palette.surface,
        side: const BorderSide(color: Palette.border),
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontFamily: Fonts.body, fontSize: 15, fontWeight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Palette.link)),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? Palette.accent : Palette.switchOff,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Palette.plumSelected,
      contentTextStyle: TextStyle(color: Palette.text),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Palette.surface),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Palette.surface),
    navigationBarTheme: NavigationBarThemeData(
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? Palette.link : Palette.textMuted),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected) ? Palette.link : Palette.textMuted,
        ),
      ),
    ),
    dividerColor: Palette.divider,
  );
}
