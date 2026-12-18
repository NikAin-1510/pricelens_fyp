import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pricelens/main.dart';
import 'package:pricelens/models/history_record.dart';
import 'package:pricelens/presentation/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockOnline();
  });

  testWidgets('a long cart scrolls while its total stays at the bottom', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final s = testServices();
    await tester.pumpWidget(PriceLensApp(services: s));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    await s.auth.loginWithGoogle();
    for (var i = 1; i <= 8; i++) {
      s.cart.add(originalPrice: '${i}000', originalCurrency: 'IDR', convertedPrice: 1, tripId: s.trips.activeTripId);
    }
    AppRoutes.goWith(tester.state<NavigatorState>(find.byType(Navigator).first), AppRoutes.cart);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final totalTop = tester.getTopLeft(find.text('CART TOTAL · MYR')).dy;
    final list = find.byType(ListView);
    expect(tester.getBottomLeft(list).dy, lessThanOrEqualTo(totalTop), reason: 'items never slide under the total');

    await tester.drag(list, const Offset(0, -400));
    await tester.pump();
    expect(tester.getTopLeft(find.text('CART TOTAL · MYR')).dy, totalTop, reason: 'the total does not move');
    expect(find.text('Checkout'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('over budget shows a minus amount', (tester) async {
    final s = testServices();
    await tester.pumpWidget(PriceLensApp(services: s));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 300));
    await s.auth.loginWithGoogle();
    await tester.pump();
    s.trips.setBudget(s.trips.activeTripId, 100);
    s.history.add(from: 'Hotel', fromCurrency: 'MYR', toMYR: 500, country: 'MY', kind: RecordKind.manualExpense);
    AppRoutes.goWith(tester.state<NavigatorState>(find.byType(Navigator).first), AppRoutes.insights);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('OVER BUDGET'), findsOneWidget);
    expect(find.text('-RM 400.00'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
