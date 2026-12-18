import 'package:flutter/material.dart';

/// Brand colours of the PriceLens blue palette.
///
/// With [colorSafe] on, the app uses a small colour-blind friendly set
/// (Okabe-Ito): blues for normal and good states, orange for warnings, and
/// no red/green pairs.
class Brand {
  Brand._();

  /// Set from the colour-blind friendly setting before each build.
  static bool colorSafe = false;

  static bool get _s => colorSafe;

  static Color get blue => _s ? const Color(0xFF0072B2) : const Color(0xFF2C6BED);
  static Color get purple => _s ? const Color(0xFF005A8C) : const Color(0xFF7B3FE4);
  static Color get violet => _s ? const Color(0xFF0072B2) : const Color(0xFF9D4EDD);
  static Color get cyan => _s ? const Color(0xFF56B4E9) : const Color(0xFF4CC9F0);
  static Color get green => _s ? const Color(0xFF56B4E9) : const Color(0xFF00D28C);
  static Color get greenDark => _s ? const Color(0xFF0072B2) : const Color(0xFF0CA678);
  static Color get red => _s ? const Color(0xFFD55E00) : const Color(0xFFD4183D);
  static const Color ink = Color(0xFF1A1A2E);
  static const Color night = Color(0xFF080E28);

  /// Primary buttons.
  static LinearGradient get button => LinearGradient(colors: [blue, purple]);

  /// Scan FAB, badges, avatar.
  static LinearGradient get fab =>
      LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [cyan, violet]);

  static LinearGradient get overBudget => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [red, _s ? const Color(0xFF8F3F00) : const Color(0xFF8A0E2A)],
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

/// Theme-dependent surface & text colours, mirroring the prototype tokens.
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
  Color get dangerSoft => isDark
      ? Brand.red.withValues(alpha: 0.12)
      : (Brand.colorSafe ? const Color(0xFFFFF1E6) : const Color(0xFFFFF0F0));
  Color get successSoft => isDark
      ? Brand.green.withValues(alpha: 0.12)
      : (Brand.colorSafe ? const Color(0xFFE6F2FA) : const Color(0xFFE3F7EF));
  Color get successBorder => isDark
      ? Brand.green.withValues(alpha: 0.35)
      : (Brand.colorSafe ? const Color(0xFFB3D7EE) : const Color(0xFFBFE9D8));
  Color get headerIcon => isDark
      ? (_hc ? const Color(0xFFC9D6F0) : const Color(0xFF5A85CC))
      : (_hc ? Colors.black : const Color(0xFF555555));
  Color get backButton => isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF0F0F0);
}

/// Background/foreground pair for a currency code badge.
class CurrencyBadgeColors {
  CurrencyBadgeColors._();

  static Map<String, (Color, Color)> get _badges => {
    'IDR': (const Color(0xFFE6F7FD), Brand.colorSafe ? Brand.blue : const Color(0xFF0E7FA6)),
    'MYR': (const Color(0xFFEAF1FE), Brand.blue),
    'SGD': (const Color(0xFFEAF1FE), Brand.blue),
    'THB': (
      Brand.colorSafe ? const Color(0xFFFFF1E6) : const Color(0xFFE3F7EF),
      Brand.colorSafe ? const Color(0xFF9A4A00) : Brand.greenDark,
    ),
    'USD': (const Color(0xFFF1E9FC), Brand.purple),
  };

  /// Bar colours for the "By currency" breakdown. The colour-blind set
  /// uses blue, orange, sky blue and dark orange, which stay distinct for
  /// all types. THB matches its badge.
  static Map<String, Color> get _bars => Brand.colorSafe
      ? const {
          'IDR': Color(0xFF0072B2),
          'USD': Color(0xFFE69F00),
          'SGD': Color(0xFF56B4E9),
          'THB': Color(0xFF9A4A00),
          'MYR': Color(0xFF7A7A7A),
        }
      : {
          'IDR': Brand.blue,
          'USD': Brand.purple,
          'SGD': Brand.greenDark,
          'THB': const Color(0xFFDF802C),
          'MYR': Brand.cyan,
        };

  static (Color, Color) badge(String currency) => _badges[currency] ?? (const Color(0xFFEAF1FE), Brand.blue);

  static Color bar(String currency, Color fallback) => _bars[currency] ?? fallback;
}
