import 'package:flutter/material.dart';

/// Brand colours of the PriceLens blue palette.
class Brand {
  Brand._();

  static const Color blue = Color(0xFF2C6BED);
  static const Color purple = Color(0xFF7B3FE4);
  static const Color violet = Color(0xFF9D4EDD);
  static const Color cyan = Color(0xFF4CC9F0);
  static const Color green = Color(0xFF00D28C);
  static const Color greenDark = Color(0xFF0CA678);
  static const Color red = Color(0xFFD4183D);
  static const Color ink = Color(0xFF1A1A2E);
  static const Color night = Color(0xFF080E28);

  /// Primary buttons.
  static const LinearGradient button = LinearGradient(colors: [blue, purple]);

  /// Scan FAB, badges, avatar.
  static const LinearGradient fab = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [cyan, violet],
  );

  static const LinearGradient overBudget = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [red, Color(0xFF8A0E2A)],
  );

  static ThemeData theme(Brightness brightness, {String? fontFamily}) {
    final dark = brightness == Brightness.dark;
    return ThemeData(
      brightness: brightness,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: dark ? night : const Color(0xFFF6F8FF),
      colorScheme: ColorScheme.fromSeed(seedColor: blue, brightness: brightness),
      splashFactory: InkSparkle.splashFactory,
      textSelectionTheme: TextSelectionThemeData(cursorColor: dark ? cyan : blue),
    );
  }
}

/// Surface and text colours for the light and dark (Aurora) themes.
class Palette {
  final bool isDark;

  /// Stronger text and borders for low vision (also follows the phone's
  /// own high-contrast setting).
  final bool highContrast;

  const Palette(this.isDark, {this.highContrast = false});

  static Palette of(BuildContext context) =>
      Palette(Theme.of(context).brightness == Brightness.dark, highContrast: MediaQuery.highContrastOf(context));

  bool get _hc => highContrast;

  Color get card => isDark ? Colors.white.withValues(alpha: _hc ? 0.1 : 0.06) : Colors.white;
  Color get cardBorder => isDark
      ? Colors.white.withValues(alpha: _hc ? 0.45 : 0.1)
      : (_hc ? const Color(0xFF6B6B7B) : const Color(0xFFEEEEEE));
  Color get text => isDark ? Colors.white : (_hc ? Colors.black : Brand.ink);
  Color get textSub => isDark
      ? (_hc ? const Color(0xFFC9D6F0) : const Color(0xFF4A6899))
      : (_hc ? const Color(0xFF3A3A48) : const Color(0xFF999999));
  Color get label => isDark
      ? (_hc ? const Color(0xFFB4C4E4) : const Color(0xFF3A5880))
      : (_hc ? const Color(0xFF444452) : const Color(0xFFAAAAAA));
  Color get accent => isDark ? Brand.cyan : (_hc ? const Color(0xFF1846B8) : Brand.blue);
  Color get soft => isDark ? Brand.cyan.withValues(alpha: 0.08) : const Color(0xFFEFF6FF);
  Color get softBorder => isDark
      ? Brand.cyan.withValues(alpha: _hc ? 0.6 : 0.2)
      : (_hc ? const Color(0xFF1846B8) : const Color(0xFFDBEAFE));
  Color get input => isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF5F7FF);
  Color get divider => isDark
      ? Colors.white.withValues(alpha: _hc ? 0.3 : 0.06)
      : (_hc ? const Color(0xFF8A8A98) : const Color(0xFFF0F0F0));
  Color get track => isDark
      ? Colors.white.withValues(alpha: _hc ? 0.2 : 0.08)
      : (_hc ? const Color(0xFFB8C2D6) : const Color(0xFFEAEFF7));
  Color get sheet => isDark ? const Color(0xFF0C1430) : Colors.white;
  Color get muted => isDark
      ? (_hc ? const Color(0xFF9DB0D6) : const Color(0xFF2A4A7A))
      : (_hc ? const Color(0xFF55555F) : const Color(0xFFCCCCCC));
  Color get dangerSoft => isDark ? Brand.red.withValues(alpha: 0.12) : const Color(0xFFFFF0F0);
  Color get successSoft => isDark ? Brand.green.withValues(alpha: 0.12) : const Color(0xFFE3F7EF);
  Color get successBorder => isDark ? Brand.green.withValues(alpha: 0.35) : const Color(0xFFBFE9D8);
  Color get headerIcon => isDark
      ? (_hc ? const Color(0xFFC9D6F0) : const Color(0xFF5A85CC))
      : (_hc ? Colors.black : const Color(0xFF555555));
  Color get backButton => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF0F0F0);
}

/// Background/foreground pair for a currency code badge.
class CurrencyBadgeColors {
  CurrencyBadgeColors._();

  static const Map<String, (Color, Color)> _badges = {
    'IDR': (Color(0xFFE6F7FD), Color(0xFF0E7FA6)),
    'MYR': (Color(0xFFEAF1FE), Brand.blue),
    'SGD': (Color(0xFFEAF1FE), Brand.blue),
    'THB': (Color(0xFFE3F7EF), Brand.greenDark),
    'USD': (Color(0xFFF1E9FC), Brand.purple),
  };

  /// Bar colours for the "By currency" breakdown.
  static const Map<String, Color> _bars = {
    'IDR': Brand.blue,
    'USD': Brand.purple,
    'SGD': Brand.greenDark,
    'THB': Color(0xFFDF802C),
    'MYR': Brand.cyan,
  };

  static (Color, Color) badge(String currency) => _badges[currency] ?? (const Color(0xFFEAF1FE), Brand.blue);

  static Color bar(String currency, Color fallback) => _bars[currency] ?? fallback;
}
