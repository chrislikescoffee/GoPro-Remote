import 'package:flutter/material.dart';

class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.text2,
    required this.text3,
    required this.cyan,
    required this.cyanDim,
    required this.cyanBorder,
    required this.red,
    required this.redGlow,
    required this.green,
    required this.amber,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color border;
  final Color borderStrong;
  final Color text;
  final Color text2;
  final Color text3;
  final Color cyan;
  final Color cyanDim;
  final Color cyanBorder;
  final Color red;
  final Color redGlow;
  final Color green;
  final Color amber;

  static const dark = AppColors(
    bg: Color(0xFF0A0D12),
    surface: Color(0xFF131820),
    surface2: Color(0xFF1B222D),
    surface3: Color(0xFF242D3B),
    border: Color(0x14FFFFFF),
    borderStrong: Color(0x29FFFFFF),
    text: Color(0xFFF3F7FC),
    text2: Color(0xFF9AA7BC),
    text3: Color(0xFF637085),
    cyan: Color(0xFF00D4FF),
    cyanDim: Color(0x2400D4FF),
    cyanBorder: Color(0x6600D4FF),
    red: Color(0xFFFF3B4E),
    redGlow: Color(0x61FF3B4E),
    green: Color(0xFF22D37A),
    amber: Color(0xFFFFB020),
  );

  static const light = AppColors(
    bg: Color(0xFFF4F6FA),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEEF2F7),
    surface3: Color(0xFFE2E8F0),
    border: Color(0x170F172A),
    borderStrong: Color(0x2E0F172A),
    text: Color(0xFF0F172A),
    text2: Color(0xFF475569),
    text3: Color(0xFF64748B),
    cyan: Color(0xFF0088CC),
    cyanDim: Color(0x1F0088CC),
    cyanBorder: Color(0x660088CC),
    red: Color(0xFFE52E42),
    redGlow: Color(0x4DE52E42),
    green: Color(0xFF16A34A),
    amber: Color(0xFFD97706),
  );

  @override
  AppColors copyWith({
    Color? bg,
    Color? surface,
    Color? surface2,
    Color? surface3,
    Color? border,
    Color? borderStrong,
    Color? text,
    Color? text2,
    Color? text3,
    Color? cyan,
    Color? cyanDim,
    Color? cyanBorder,
    Color? red,
    Color? redGlow,
    Color? green,
    Color? amber,
  }) {
    return AppColors(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      surface3: surface3 ?? this.surface3,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      text: text ?? this.text,
      text2: text2 ?? this.text2,
      text3: text3 ?? this.text3,
      cyan: cyan ?? this.cyan,
      cyanDim: cyanDim ?? this.cyanDim,
      cyanBorder: cyanBorder ?? this.cyanBorder,
      red: red ?? this.red,
      redGlow: redGlow ?? this.redGlow,
      green: green ?? this.green,
      amber: amber ?? this.amber,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      surface3: Color.lerp(surface3, other.surface3, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      text: Color.lerp(text, other.text, t)!,
      text2: Color.lerp(text2, other.text2, t)!,
      text3: Color.lerp(text3, other.text3, t)!,
      cyan: Color.lerp(cyan, other.cyan, t)!,
      cyanDim: Color.lerp(cyanDim, other.cyanDim, t)!,
      cyanBorder: Color.lerp(cyanBorder, other.cyanBorder, t)!,
      red: Color.lerp(red, other.red, t)!,
      redGlow: Color.lerp(redGlow, other.redGlow, t)!,
      green: Color.lerp(green, other.green, t)!,
      amber: Color.lerp(amber, other.amber, t)!,
    );
  }
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>() ?? AppColors.dark;
}

class AppTheme {
  static ThemeData buildDark() => _build(Brightness.dark, AppColors.dark);
  static ThemeData buildLight() => _build(Brightness.light, AppColors.light);

  static ThemeData _build(Brightness brightness, AppColors c) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: c.bg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.cyan,
        onPrimary: brightness == Brightness.dark ? const Color(0xFF04131C) : Colors.white,
        secondary: c.red,
        onSecondary: Colors.white,
        error: c.red,
        onError: Colors.white,
        surface: c.surface,
        onSurface: c.text,
      ),
      extensions: [c],
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.surface2,
        contentTextStyle: TextStyle(color: c.text, fontWeight: FontWeight.w600),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.cyanBorder),
        ),
      ),
    );
  }
}
