import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pricelens/main.dart';
import 'package:pricelens/data/currency_data.dart';
import 'package:pricelens/services/rates_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  setUp(mockOnline);

  testWidgets('Splash, then log in screen, then Home as a guest', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(PriceLensApp(services: testServices()));
    expect(find.text('Scan prices · Convert instantly'), findsOneWidget);

    // Nobody is signed in, so the splash moves on to the log in screen.
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    // A guest can skip logging in.
    await tester.tap(find.text('Continue as guest'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('YOU GET · 🇲🇾 MYR'), findsOneWidget);
    expect(find.textContaining('GPS: 🇮🇩 Indonesia'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget); // bottom nav

    // Unmount so the rates refresh timer and aurora ticker are disposed.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the rate graph can compare currencies and drop them again', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The aurora background never stops moving, so wait a fixed time.
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(PriceLensApp(services: testServices()));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Continue as guest'));
    await settle();

    expect(find.text('Filter'), findsOneWidget);
    for (final range in ['1D', '7D', '1M', '1Y']) {
      expect(find.text(range), findsOneWidget);
    }
    await tester.ensureVisible(find.text('1Y'));
    await tester.tap(find.text('1Y'));
    await settle();
    await tester.ensureVisible(find.text('Compare'));
    await tester.tap(find.text('Compare'));
    await settle();
    expect(find.text('Compare with'), findsOneWidget);
    await tester.tap(find.text('Saudi Riyal').first);
    await settle();

    expect(find.text('% change'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).last);
    await settle();
    expect(find.text('per 1 MYR'), findsOneWidget);

    // Ringgit against itself would be flat, so it is shown in US dollars.
    await tester.tap(find.text('Compare'));
    await settle();
    await tester.tap(find.text('Malaysian Ringgit').first);
    await settle();
    expect(find.text('MYR/USD'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the graph explains what RM 100 buys then and now', (tester) async {
    // Rupiah was 4,000 per ringgit on every past day and is 4,400 now.
    final past = {
      for (var i = 0; i <= 31; i++)
        () {
          final d = DateTime.now().subtract(Duration(days: i));
          return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        }(): {
          'idr': 4000.0,
          'usd': 0.25,
        },
    };
    SharedPreferences.setMockInitialValues({'rate_history': jsonEncode(past)});
    tester.view.physicalSize = const Size(360, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(PriceLensApp(services: testServices(ratesApi: _FixedRates())));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Continue as guest'));
    await settle();

    expect(find.text('What RM 100 gets you'), findsOneWidget);
    expect(find.text('400,000 → 440,000 IDR'), findsOneWidget);
    expect(find.text('40,000 IDR more'), findsOneWidget);

    // MYR is drawn in US dollars, so adding USD as well is refused.
    for (final name in ['Malaysian Ringgit', 'US Dollar']) {
      await tester.ensureVisible(find.text('Compare'));
      await tester.tap(find.text('Compare'));
      await settle();
      await tester.tap(find.text(name).first);
      await settle();
    }
    expect(find.text('25.00 → 24.00 USD'), findsOneWidget);
    expect(find.text('1.00 USD less'), findsOneWidget);
    expect(find.textContaining('are the same line'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}

class _FixedRates extends RatesApi {
  @override
  Future<RatesSnapshot?> fetch(List<String> codes) async => RatesSnapshot(
    perMyr: {...CurrencyData.fallbackRates, 'IDR': 4400, 'USD': 0.24},
    updatedAt: DateTime.now(),
    source: 'test',
  );
}
