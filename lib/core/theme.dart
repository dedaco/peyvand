import 'package:flutter/material.dart';

/// پیوند — پالت نارنجی پاستلی
class P {
  // pastel orange palette
  static const Color accentDark = Color(0xFFFFAB76); // dark theme accent
  static const Color accentLight = Color(0xFFF2A065); // light theme accent
  static const Color accentInkDark = Color(0xFF2E1503); // text on accent (dark)
  static const Color accentInkLight = Color(0xFF331B04); // text on accent (light)

  static const Color bgDark = Color(0xFF12100D);
  static const Color surfaceDark = Color(0xFF1C1915);
  static const Color surface2Dark = Color(0xFF26221D);
  static const Color lineDark = Color(0xFF332C24);
  static const Color textDark = Color(0xFFF6F0E9);
  static const Color text2Dark = Color(0xFFA89784);

  static const Color bgLight = Color(0xFFFDF8F3);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surface2Light = Color(0xFFF6EAE0);
  static const Color lineLight = Color(0xFFEADDCF);
  static const Color textLight = Color(0xFF241A12);
  static const Color text2Light = Color(0xFF7A6A5A);

  static const Color dangerDark = Color(0xFFFF8A7A);
  static const Color dangerLight = Color(0xFFD64545);
  static const Color blue = Color(0xFF5AA9FF);
}

/// Theme tokens resolved per brightness.
class T {
  final Color bg, surface, surface2, line, text, text2, accent, accentInk, danger, blue;
  const T({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.text2,
    required this.accent,
    required this.accentInk,
    required this.danger,
    required this.blue,
  });

  static T of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark
        ? T(
            bg: P.bgDark, surface: P.surfaceDark, surface2: P.surface2Dark,
            line: P.lineDark, text: P.textDark, text2: P.text2Dark,
            accent: P.accentDark, accentInk: P.accentInkDark,
            danger: P.dangerDark, blue: P.blue,
          )
        : T(
            bg: P.bgLight, surface: P.surfaceLight, surface2: P.surface2Light,
            line: P.lineLight, text: P.textLight, text2: P.text2Light,
            accent: P.accentLight, accentInk: P.accentInkLight,
            danger: P.dangerLight, blue: P.blue,
          );
  }
}

ThemeData buildAppTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final accent = dark ? P.accentDark : P.accentLight;
  final bg = dark ? P.bgDark : P.bgLight;
  final surface = dark ? P.surfaceDark : P.surfaceLight;
  final text = dark ? P.textDark : P.textLight;
  final danger = dark ? P.dangerDark : P.dangerLight;

  final colorScheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: brightness,
  ).copyWith(
    primary: accent,
    onPrimary: dark ? P.accentInkDark : P.accentInkLight,
    secondary: P.blue,
    surface: surface,
    error: danger,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: bg,
    fontFamily: 'Vazirmatn',
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: text,
      ),
      iconTheme: IconThemeData(color: text),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: dark ? P.lineDark : P.lineLight, width: 1),
      ),
      margin: EdgeInsets.zero,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: dark ? P.accentInkDark : P.accentInkLight,
        disabledBackgroundColor: dark ? P.surface2Dark : P.surface2Light,
        disabledForegroundColor: dark ? P.text2Dark : P.text2Light,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        side: BorderSide(color: dark ? P.lineDark : P.lineLight),
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? P.surface2Dark : P.surface2Light,
      hintStyle: TextStyle(color: dark ? P.text2Dark : P.text2Light, fontSize: 13.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accent, width: 1.4),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? P.surface2Dark : P.surfaceLight,
      contentTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 13.5,
        color: text,
        fontWeight: FontWeight.w600,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    dividerTheme: DividerThemeData(color: dark ? P.lineDark : P.lineLight, thickness: 1),
    listTileTheme: ListTileThemeData(
      iconColor: dark ? P.text2Dark : P.text2Light,
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn', fontSize: 14.5, fontWeight: FontWeight.w700, color: text,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn', fontSize: 12.5, color: dark ? P.text2Dark : P.text2Light,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn', fontSize: 16, fontWeight: FontWeight.w700, color: text,
      ),
      contentTextStyle: TextStyle(
        fontFamily: 'Vazirmatn', fontSize: 13.5, height: 1.7, color: text,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? (dark ? P.accentInkDark : P.accentInkLight) : (dark ? P.text2Dark : P.text2Light)),
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? accent : (dark ? P.lineDark : P.lineLight)),
    ),
  );
}
