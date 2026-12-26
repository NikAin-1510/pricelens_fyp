import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../services/app_services.dart';
import 'app_routes.dart';
import 'theme.dart';

// ─────────────────────────────── Logo ───────────────────────────────

/// The gradient "P" mark.
class PriceLensLogo extends StatelessWidget {
  final double size;

  const PriceLensLogo({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return Image.asset('assets/logo_p.png', height: size * 1.32, filterQuality: FilterQuality.high);
  }
}

/// Mark + "PriceLens" word, used on the splash screen.
class PriceLensWordmark extends StatelessWidget {
  final double width;

  const PriceLensWordmark({super.key, this.width = 272});

  @override
  Widget build(BuildContext context) {
    final markSize = width * 0.2;
    return SizedBox(
      width: width,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PriceLensLogo(size: markSize),
          SizedBox(width: width * 0.04),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'PriceLens',
                style: TextStyle(
                  fontSize: width * 0.15,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────── Aurora background ───────────────────────────

/// Soft, slowly drifting colour blobs behind every screen.
class AuroraBackground extends StatefulWidget {
  final bool dark;

  const AuroraBackground({super.key, required this.dark});

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _seconds = ValueNotifier(0);
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Stays still when the phone's "remove animations" setting is on.
    final still = MediaQuery.disableAnimationsOf(context);
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  /// The blobs move slowly, so 30 repaints a second look the same as 120.
  void _tick(Duration elapsed) {
    final seconds = elapsed.inMilliseconds / 1000;
    if (seconds - _seconds.value >= 1 / 30) _seconds.value = seconds;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(painter: _AuroraPainter(_seconds, widget.dark), size: Size.infinite),
    );
  }
}

class _Blob {
  final double w, h;
  final double? top, left, right, bottom; // fractions: top/bottom of height, left/right of width
  final Color color;
  final double period;
  final Offset drift;
  final double grow;

  const _Blob(
    this.w,
    this.h,
    this.color,
    this.period,
    this.drift,
    this.grow, {
    this.top,
    this.left,
    this.right,
    this.bottom,
  });
}

class _AuroraPainter extends CustomPainter {
  final ValueNotifier<double> seconds;
  final bool dark;

  _AuroraPainter(this.seconds, this.dark) : super(repaint: seconds);

  static const _f1 = (Offset(20, 28), 1.08);
  static const _f2 = (Offset(-26, 18), 1.05);
  static const _f3 = (Offset(18, -22), 1.1);

  static final List<_Blob> _darkBlobs = [
    _Blob(420, 320, const Color(0x854CC9F0), 14, _f1.$1, _f1.$2, top: -0.08, left: -0.15),
    _Blob(360, 420, const Color(0x7A9D4EDD), 17, _f2.$1, _f2.$2, top: 0.05, right: -0.18),
    _Blob(500, 260, const Color(0x5200D28C), 20, _f3.$1, _f3.$2, top: 0.28, left: 0.05),
    _Blob(300, 300, const Color(0x663AB8E0), 19, _f1.$1, _f1.$2, bottom: 0.12, right: -0.05),
    _Blob(380, 220, const Color(0x4D823CC8), 22, _f2.$1, _f2.$2, bottom: 0.05, left: -0.10),
  ];

  static final List<_Blob> _lightBlobs = [
    _Blob(500, 350, const Color(0x1F4CC9F0), 14, _f1.$1, _f1.$2, top: -0.10, left: -0.20),
    _Blob(400, 400, const Color(0x1A9D4EDD), 17, _f2.$1, _f2.$2, top: 0.10, right: -0.20),
    _Blob(500, 250, const Color(0x142C6BED), 20, _f3.$1, _f3.$2, bottom: 0.10, left: 0.10),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader =
            (dark
                    ? const LinearGradient(
                        begin: Alignment(-0.2, -1),
                        end: Alignment(0.2, 1),
                        colors: [Color(0xFF080E28), Color(0xFF0B1437), Color(0xFF090D2E)],
                        stops: [0, 0.45, 1],
                      )
                    : const LinearGradient(colors: [Color(0xFFF6F8FF), Color(0xFFF6F8FF)]))
                .createShader(rect),
    );

    final t = seconds.value;
    for (final b in dark ? _darkBlobs : _lightBlobs) {
      // 0 → 1 → 0 over one period, eased like CSS ease-in-out.
      final phase = (1 - math.cos(2 * math.pi * t / b.period)) / 2;
      final scale = 1 + (b.grow - 1) * phase;
      final w = b.w * 1.3 * scale, h = b.h * 1.3 * scale; // a bit larger to mimic the CSS blur
      final left = b.left != null ? b.left! * size.width : size.width - b.right! * size.width - b.w;
      final top = b.top != null ? b.top! * size.height : size.height - b.bottom! * size.height - b.h;
      final center = Offset(left + b.w / 2, top + b.h / 2) + b.drift * phase;

      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.scale(w / 2, h / 2);
      final unit = Rect.fromCircle(center: Offset.zero, radius: 1);
      // A rect, not an oval: the gradient already fades to clear at the circle's
      // edge, and a tiny oval scaled this much is drawn with a visibly jagged rim.
      canvas.drawRect(
        unit,
        Paint()
          ..shader = RadialGradient(
            colors: [
              b.color,
              b.color.withValues(alpha: b.color.a * 0.45),
              b.color.withValues(alpha: 0),
            ],
            stops: const [0, 0.4, 1],
          ).createShader(unit),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter oldDelegate) => oldDelegate.dark != dark;
}

// ─────────────────────────── Scaffold & navigation ───────────────────────────

/// Screen frame: aurora background, safe area and (optionally) the bottom nav.
class AppScaffold extends StatelessWidget {
  final Widget child;

  /// Highlighted tab; null when the screen is not a tab.
  final String? tab;
  final bool showNav;

  /// Forces the dark aurora (splash & scanner) regardless of the theme.
  final bool forceDark;

  /// Optional colour laid over the background (camera dimming on the scanner).
  final Color? tint;

  /// Replaces the aurora (the scanner shows the live camera here).
  final Widget? background;

  const AppScaffold({
    super.key,
    required this.child,
    this.tab,
    this.showNav = true,
    this.forceDark = false,
    this.tint,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    final dark = forceDark || Palette.of(context).isDark;
    return Scaffold(
      extendBody: true,
      resizeToAvoidBottomInset: false,
      backgroundColor: dark ? Brand.night : const Color(0xFFF6F8FF),
      body: Stack(
        children: [
          Positioned.fill(child: background ?? AuroraBackground(dark: dark)),
          if (tint != null) Positioned.fill(child: ColoredBox(color: tint!)),
          SafeArea(bottom: false, child: child),
        ],
      ),
      bottomNavigationBar: showNav ? BottomNav(current: tab) : null,
    );
  }
}

/// Space to leave under scrollable content so it clears the bottom nav.
const double kNavClearance = 112;

/// The bar at the bottom that links the main pages:
/// Home · Insights · [Scan] · History · Profile.
///
/// Scan is the raised round button in the middle because it is the main
/// feature. The tab of the page on screen is highlighted ([current]).
/// Tapping a tab goes through [AppRoutes.go].
class BottomNav extends StatelessWidget {
  final String? current;

  const BottomNav({super.key, this.current});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final active = p.accent;
    final inactive = p.isDark ? const Color(0xFFB4C4E4) : const Color(0xFFBBBBBB);
    final inset = MediaQuery.paddingOf(context).bottom;

    Widget item(String route, IconData icon, String label) {
      final on = current == route;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => AppRoutes.go(context, route),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 21, color: on ? active : inactive),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: on ? active : inactive,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 81 + inset,
      child: Stack(
        children: [
          Positioned.fill(
            top: 20,
            child: Container(
              decoration: BoxDecoration(
                color: p.isDark ? const Color(0xEB080E28) : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: p.isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF0F0F0),
                    width: 0.5,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 16 + inset),
            // The bar has a fixed height, so its short labels don't grow with large text.
            child: MediaQuery.withNoTextScaling(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  item(AppRoutes.home, Icons.home_outlined, 'Home'),
                  item(AppRoutes.insights, Icons.pie_chart_outline, 'Insights'),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => AppRoutes.go(context, AppRoutes.scan),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: Brand.fab,
                              border: Border.all(color: p.isDark ? Brand.night : Colors.white, width: 2.5),
                              boxShadow: [
                                BoxShadow(
                                  color: Brand.violet.withValues(alpha: 0.35),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Icon(Icons.crop_free, size: 20, color: Colors.white),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Scan',
                            style: TextStyle(fontSize: 10, color: active, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                  item(AppRoutes.history, Icons.history, 'History'),
                  item(AppRoutes.profile, Icons.person_outline, 'Profile'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Header row: optional back button + logo on the left, [trailing] on the right.
class AppHeader extends StatelessWidget {
  final bool showBack;
  final Widget? trailing;

  const AppHeader({super.key, this.showBack = false, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      child: Row(
        children: [
          if (showBack) ...[
            CircleIconButton(icon: Icons.arrow_back, onTap: () => AppRoutes.back(context)),
            const SizedBox(width: 12),
          ],
          const PriceLensLogo(),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final Color? background;
  final Color? color;

  const CircleIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 36,
    this.background,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: background ?? p.backButton,
      shape: CircleBorder(),
      child: InkWell(
        customBorder: CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, size: size * 0.5, color: color ?? p.text),
        ),
      ),
    );
  }
}

/// Header cart icon with the live item count.
class CartIconButton extends StatelessWidget {
  const CartIconButton({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = AppServices.of(context).cart;
    final p = Palette.of(context);
    return ListenableBuilder(
      listenable: cart,
      builder: (context, _) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => AppRoutes.go(context, AppRoutes.cart),
        child: Padding(
          padding: EdgeInsets.all(6),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(Icons.shopping_cart_outlined, size: 21, color: p.headerIcon),
              if (cart.count > 0) Positioned(top: -7, right: -8, child: CountBadge(count: cart.count)),
            ],
          ),
        ),
      ),
    );
  }
}

class CountBadge extends StatelessWidget {
  final int count;
  final double size;

  const CountBadge({super.key, required this.count, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      padding: EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(gradient: Brand.fab, borderRadius: BorderRadius.circular(size)),
      child: Text(
        '$count',
        style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700),
      ),
    );
  }
}

// ─────────────────────────────── Building blocks ───────────────────────────────

class ScreenTitle extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final double fontSize;

  const ScreenTitle({super.key, required this.title, this.trailing, this.fontSize = 22});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w500, color: p.text, height: 1.22),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Small uppercase caption above a value ("YOU PAY", "TRIP NAME", …).
class Caption extends StatelessWidget {
  final String text;
  final Color? color;

  /// Adds a red asterisk for a field that must be filled in.
  final bool required;

  const Caption(this.text, {super.key, this.color, this.required = false});

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 9.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.5,
      color: color ?? Palette.of(context).label,
    );
    if (!required) return Text(text, style: style);
    return Semantics(
      container: true,
      label: '$text, required',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          text: text,
          style: style,
          children: [
            TextSpan(
              text: ' *',
              style: TextStyle(color: Brand.red, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small note explaining the asterisk.
class RequiredNote extends StatelessWidget {
  const RequiredNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: TextStyle(fontSize: 10, color: Palette.of(context).textSub),
        children: [
          TextSpan(
            text: '* ',
            style: TextStyle(color: Brand.red, fontWeight: FontWeight.w800),
          ),
          TextSpan(text: 'Required'),
        ],
      ),
    );
  }
}

/// Rounded surface with the theme's card colour and hairline border.
class PLCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final Gradient? gradient;
  final VoidCallback? onTap;

  const PLCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 16,
    this.color,
    this.borderColor,
    this.gradient,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: gradient != null ? BorderSide.none : BorderSide(color: borderColor ?? p.cardBorder, width: 0.8),
    );
    return Container(
      decoration: ShapeDecoration(shape: shape, color: gradient == null ? (color ?? p.card) : null, gradient: gradient),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Full-width pill button with the brand gradient.
class GradientButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final double height;
  final double fontSize;
  final bool expand;

  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.gradient,
    this.height = 46,
    this.fontSize = 13,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Container(
        height: height,
        width: expand ? double.infinity : null,
        decoration: BoxDecoration(gradient: gradient ?? Brand.button, borderRadius: BorderRadius.circular(height)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(height),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[Icon(icon, size: fontSize + 3, color: Colors.white), const SizedBox(width: 8)],
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pill button with an outline (secondary action).
class OutlinePillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final Color? color;
  final Color? background;
  final Color? borderColor;
  final double height;
  final double fontSize;

  const OutlinePillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.color,
    this.background,
    this.borderColor,
    this.height = 46,
    this.fontSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final fg = color ?? p.text;
    return Material(
      color: background ?? p.card,
      shape: StadiumBorder(side: BorderSide(color: borderColor ?? p.cardBorder)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Icon(icon, size: fontSize + 2, color: fg), const SizedBox(width: 8)],
                Text(
                  label,
                  style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w500, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PLToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const PLToggle({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 44,
        height: 26,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          color: value ? p.accent : (p.isDark ? Colors.white.withValues(alpha: 0.15) : const Color(0xFFDDDDDD)),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: 18,
            height: 18,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact dropdown styled as a pill or a box.
class PLDropdown<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final TextStyle? style;
  final Color? arrowColor;
  final Color? background;
  final Color? borderColor;
  final Color? menuColor;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool expand;
  final Widget? leading;

  const PLDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.style,
    this.arrowColor,
    this.background,
    this.borderColor,
    this.menuColor,
    this.radius = 999,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    this.expand = false,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final textStyle = Theme.of(
      context,
    ).textTheme.bodyMedium!.merge(style ?? TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.accent));
    final dropdown = DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        // A value missing from the list (e.g. a trip still loading) would
        // stop the page from drawing, so it shows empty instead.
        value: options.any((o) => o.$1 == value) ? value : null,
        isDense: true,
        isExpanded: expand,
        style: textStyle,
        dropdownColor: menuColor ?? p.sheet,
        borderRadius: BorderRadius.circular(12),
        icon: Padding(
          padding: const EdgeInsets.only(left: 5),
          child: Text('▼', style: TextStyle(fontSize: 8, color: arrowColor ?? textStyle.color)),
        ),
        items: [
          for (final (v, label) in options)
            DropdownMenuItem<T>(
              value: v,
              child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
            ),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background ?? p.soft,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? p.softBorder),
      ),
      child: leading == null
          ? dropdown
          : Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              children: [
                leading!,
                const SizedBox(width: 6),
                expand ? Expanded(child: dropdown) : Flexible(child: dropdown),
              ],
            ),
    );
  }
}

/// Single-line text input in a soft rounded box.
class PLTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final TextInputType? keyboardType;
  final TextStyle? style;
  final bool autofocus;
  final TextAlign textAlign;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final EdgeInsetsGeometry padding;
  final bool obscureText;
  final Widget? suffix;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;

  const PLTextField({
    super.key,
    required this.controller,
    this.hint = '',
    this.keyboardType,
    this.style,
    this.autofocus = false,
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.onSubmitted,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    this.obscureText = false,
    this.suffix,
    this.textInputAction,
    this.autofillHints,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return TextField(
      controller: controller,
      autofocus: autofocus,
      keyboardType: keyboardType,
      textAlign: textAlign,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      obscureText: obscureText,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      style: style ?? TextStyle(fontSize: 14, color: p.text),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        suffixIcon: suffix,
        hintStyle: TextStyle(color: p.textSub, fontSize: (style?.fontSize ?? 14)),
        filled: true,
        fillColor: p.input,
        contentPadding: padding,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.cardBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: p.accent),
        ),
      ),
    );
  }
}

/// Small round "−" / "+" stepper button.
class StepButton extends StatelessWidget {
  final String symbol;
  final VoidCallback onTap;
  final double size;

  const StepButton({super.key, required this.symbol, required this.onTap, this.size = 30});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: Colors.transparent,
      shape: CircleBorder(side: BorderSide(color: p.cardBorder)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Text(
              symbol,
              style: TextStyle(fontSize: size * 0.6, color: p.text, height: 1),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round icon with a tinted background (list-row leading icons, delete buttons…).
class TintedIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color background;
  final double size;
  final double radius;
  final VoidCallback? onTap;

  const TintedIcon({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    this.size = 36,
    this.radius = 999,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(radius)),
      child: Icon(icon, size: size * 0.46, color: color),
    );
    if (onTap == null) return box;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: box);
  }
}

/// Lock card shown to guests on account-only screens.
class GuestLock extends StatelessWidget {
  final String title;
  final String message;

  const GuestLock({super.key, required this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: p.isDark ? const Color(0xE6080E28) : const Color(0xF2FFFFFF),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.isDark ? Brand.cyan.withValues(alpha: 0.25) : const Color(0xFFDBEAFE)),
        boxShadow: [
          BoxShadow(
            color: p.isDark ? Brand.cyan.withValues(alpha: 0.1) : Brand.blue.withValues(alpha: 0.08),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TintedIcon(icon: Icons.lock_outline, color: p.accent, background: p.soft, size: 60),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: p.textSub, height: 1.6),
          ),
          const SizedBox(height: 24),
          GradientButton(
            label: 'Log in to unlock',
            icon: Icons.login,
            onTap: () => AppRoutes.go(context, AppRoutes.profile),
          ),
        ],
      ),
    );
  }
}

/// Opens a rounded bottom sheet in the PriceLens style.
Future<T?> showPLSheet<T>(BuildContext context, {required WidgetBuilder builder, bool draggable = false}) {
  final p = Palette.of(context);
  Widget body(BuildContext context, ScrollController? controller) => SingleChildScrollView(
    controller: controller,
    padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(color: p.cardBorder, borderRadius: BorderRadius.circular(2)),
          ),
        ),
        builder(context),
      ],
    ),
  );
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: p.sheet,
    barrierColor: const Color(0x8C080E28),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // A long list opens part way and can be pulled up to nearly full screen.
      child: draggable
          ? DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              minChildSize: 0.3,
              maxChildSize: 0.95,
              snap: true,
              snapSizes: const [0.6],
              builder: body,
            )
          : body(context, null),
    ),
  );
}

/// Title (and optional subtitle) at the top of a bottom sheet.
class SheetTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SheetTitle({super.key, required this.title, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: TextStyle(fontSize: 11, color: p.textSub)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
