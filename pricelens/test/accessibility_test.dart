import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pricelens/main.dart';
import 'package:pricelens/presentation/theme.dart';
import 'package:pricelens/presentation/app_routes.dart';
import 'package:pricelens/services/speech_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  test('spoken phrase gives ringgit and sen', () {
    expect(
      SpeechService.phrase(amount: '45,000', currencyName: 'Indonesian Rupiah', myr: 10.19),
      '45,000 Indonesian Rupiah is about 10 ringgit 19 sen',
    );
    expect(SpeechService.phrase(amount: '2', currencyName: 'Saudi Riyal', myr: 0.5), '2 Saudi Riyal is about 50 sen');
    expect(SpeechService.phrase(amount: '5', currencyName: 'US Dollar', myr: 20), '5 US Dollar is about 20 ringgit');
  });

  test('colour-blind palette swaps red and green for orange and blue', () {
    addTearDown(() => Brand.colorSafe = false);
    final normal = (Brand.red, Brand.green);
    Brand.colorSafe = true;
    expect(Brand.red, isNot(normal.$1));
    expect(Brand.green, isNot(normal.$2));
    expect(Brand.red.r, greaterThan(Brand.red.b), reason: 'warnings stay warm (orange)');
    expect(Brand.green.b, greaterThan(Brand.green.g), reason: 'good states turn blue');
  });

  testWidgets('required fields are marked with an asterisk', (tester) async {
    final semantics = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(PriceLensApp(services: testServices()));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Register'));
    await tester.pump();
    for (final label in ['NAME', 'EMAIL', 'PASSWORD', 'CONFIRM PASSWORD']) {
      expect(find.bySemanticsLabel('$label, required'), findsOneWidget, reason: label);
    }
    expect(find.text('* Required', findRichText: true), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    semantics.dispose();
  });

  for (final mode in ['visual impairment', 'dyslexia font']) {
    testWidgets('main screens fit on a small phone with $mode on', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final services = testServices();
      await tester.pumpWidget(PriceLensApp(services: services));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));

      if (mode == 'visual impairment') {
        services.settings.visionSupport = true;
      } else {
        services.settings.dyslexiaFont = true;
      }
      services.settings.colorBlindSafe = true;
      await services.auth.register(name: 'Aina', email: 'aina@example.com', password: 'secret1');

      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      for (final route in [AppRoutes.home, AppRoutes.insights, AppRoutes.history, AppRoutes.account, AppRoutes.auth]) {
        AppRoutes.goWith(navigator, route);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: 'layout problem on $route');
      }

      await tester.pumpWidget(const SizedBox());
    });
  }
}
