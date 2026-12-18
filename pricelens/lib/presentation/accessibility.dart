import 'package:flutter/widgets.dart';

import '../services/settings_service.dart';

/// Applies the accessibility settings to everything below [child].
class AccessibilityLayer extends StatelessWidget {
  final SettingsService settings;
  final Widget child;

  const AccessibilityLayer({super.key, required this.settings, required this.child});

  /// Font family used when the dyslexia-friendly font is on.
  static const String dyslexiaFont = 'OpenDyslexic';

  @override
  Widget build(BuildContext context) {
    Widget app = child;
    // Colours are switched in [Brand] itself, before the app builds.
    if (settings.visionSupport) {
      // 30% bigger than the phone's own text size, bold, stronger contrast.
      final media = MediaQuery.of(context);
      app = MediaQuery(
        data: media.copyWith(
          textScaler: TextScaler.linear(media.textScaler.scale(1) * 1.3),
          boldText: true,
          highContrast: true,
        ),
        child: app,
      );
    }
    return app;
  }
}
