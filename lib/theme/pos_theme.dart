import 'package:flutter/material.dart';

import '../domain/settings.dart';

@immutable
class PosColors extends ThemeExtension<PosColors> {
  const PosColors({
    required this.background,
    required this.card,
    required this.text,
    required this.primary,
    required this.border,
    required this.muted,
  });

  final Color background;
  final Color card;
  final Color text;
  final Color primary;
  final Color border;
  final Color muted;

  static const light = PosColors(
    background: Color(0xfff8fafc),
    card: Color(0xffffffff),
    text: Color(0xff0f172a),
    primary: Color(0xff2563eb),
    border: Color(0xffe2e8f0),
    muted: Color(0xff64748b),
  );

  static const dark = PosColors(
    background: Color(0xff0b1220),
    card: Color(0xff111827),
    text: Color(0xfff8fafc),
    primary: Color(0xff3b82f6),
    border: Color(0xff1e293b),
    muted: Color(0xff94a3b8),
  );

  static const black = PosColors(
    background: Color(0xff000000),
    card: Color(0xff0a0a0a),
    text: Color(0xfffafafa),
    primary: Color(0xff3b82f6),
    border: Color(0xff1c1c1c),
    muted: Color(0xffa3a3a3),
  );

  static PosColors of(PosThemeChoice choice) {
    switch (choice) {
      case PosThemeChoice.light:
        return light;
      case PosThemeChoice.dark:
        return dark;
      case PosThemeChoice.black:
        return black;
    }
  }

  @override
  PosColors copyWith({
    Color? background,
    Color? card,
    Color? text,
    Color? primary,
    Color? border,
    Color? muted,
  }) {
    return PosColors(
      background: background ?? this.background,
      card: card ?? this.card,
      text: text ?? this.text,
      primary: primary ?? this.primary,
      border: border ?? this.border,
      muted: muted ?? this.muted,
    );
  }

  @override
  PosColors lerp(ThemeExtension<PosColors>? other, double t) {
    if (other is! PosColors) return this;
    return PosColors(
      background: Color.lerp(background, other.background, t) ?? background,
      card: Color.lerp(card, other.card, t) ?? card,
      text: Color.lerp(text, other.text, t) ?? text,
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      border: Color.lerp(border, other.border, t) ?? border,
      muted: Color.lerp(muted, other.muted, t) ?? muted,
    );
  }
}

PosColors colorsOf(BuildContext context) {
  return Theme.of(context).extension<PosColors>() ?? PosColors.light;
}

ThemeData buildPosTheme(PosThemeChoice choice) {
  final colors = PosColors.of(choice);
  final brightness = choice == PosThemeChoice.light ? Brightness.light : Brightness.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: colors.primary,
    onPrimary: Colors.white,
    secondary: colors.primary,
    onSecondary: Colors.white,
    surface: colors.card,
    onSurface: colors.text,
    error: const Color(0xffdc2626),
    onError: Colors.white,
  );
  final radius = BorderRadius.circular(12);
  final border = OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: colors.border));
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.background,
    canvasColor: colors.background,
    dividerColor: colors.border,
    extensions: [colors],
    textTheme: ThemeData(brightness: brightness).textTheme.apply(
      bodyColor: colors.text,
      displayColor: colors.text,
    ),
    iconTheme: IconThemeData(color: colors.text),
    cardTheme: CardThemeData(
      color: colors.card,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: colors.border)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: colors.primary.withValues(alpha: 0.4),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(64, 56),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.text,
        minimumSize: const Size(64, 52),
        side: BorderSide(color: colors.border),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.card,
      labelStyle: TextStyle(color: colors.muted),
      hintStyle: TextStyle(color: colors.muted),
      border: border,
      enabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: colors.primary, width: 1.6),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colors.card,
      selectedIconTheme: IconThemeData(color: colors.primary),
      unselectedIconTheme: IconThemeData(color: colors.muted),
      selectedLabelTextStyle: TextStyle(color: colors.primary, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: TextStyle(color: colors.muted),
      indicatorColor: colors.primary.withValues(alpha: 0.14),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.card,
      indicatorColor: colors.primary.withValues(alpha: 0.14),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(color: selected ? colors.primary : colors.muted, fontSize: 12, fontWeight: FontWeight.w600);
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? colors.primary : colors.muted);
      }),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return colors.muted;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return colors.primary;
        return colors.border;
      }),
    ),
  );
}
