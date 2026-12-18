import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pricelens/models/history_record.dart';
import 'package:pricelens/services/rate_history_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a trip with the wrong country can be fixed, and deleted with its entries', () async {
    final store = MemoryUserStore();
    final s = testServices(store: store);
    await s.auth.loginWithGoogle();
    await pumpEventQueue();

    final trip = s.trips.createTrip(name: 'Mobility Philipines', country: 'ID', currency: 'IDR', budget: 250);
    s.trips.updateTrip(trip.id, name: 'Mobility Philippines', country: 'PH', currency: 'PHP', budget: 300);
    final fixed = s.trips.byId(trip.id)!;
    expect((fixed.name, fixed.country, fixed.currency, fixed.budget), ('Mobility Philippines', 'PH', 'PHP', 300));
    expect(store.tripsByUser['uid-google']![trip.id]!.currency, 'PHP', reason: 'the fix is saved to the account');

    s.history.add(
      from: 'Taxi',
      fromCurrency: 'PHP',
      toMYR: 6.4,
      country: 'PH',
      kind: RecordKind.manualExpense,
      tripId: trip.id,
    );
    s.history.removeTrip(trip.id);
    expect(s.trips.deleteTrip(trip.id), isTrue);
    expect(s.trips.byId(trip.id), isNull);
    expect(s.trips.activeTrip.id, isNot(trip.id), reason: 'another trip becomes active');
    expect(store.historyByUser['uid-google'], isEmpty);
    expect(s.trips.deleteTrip(s.trips.activeTripId), isFalse, reason: 'the last trip stays');
    s.dispose();
  });

  test('a saved entry can be corrected', () async {
    final s = testServices();
    await s.auth.loginWithGoogle();
    await pumpEventQueue();
    final entry = s.history.add(
      from: 'Taxi',
      fromCurrency: 'IDR',
      toMYR: 2,
      country: 'ID',
      kind: RecordKind.manualExpense,
      amount: 9000,
    )!;
    s.history.update(entry.copyWith(from: 'Taxi', shop: 'Taxi', amount: 90000, toMYR: 20));
    final saved = s.history.records.single;
    expect((saved.from, saved.amount, saved.toMYR), ('Taxi', 90000, 20));
    s.dispose();
  });

  test('checkout saves the shop, the cart and the rate, all linked', () async {
    final store = MemoryUserStore();
    final s = testServices(store: store);
    await s.auth.loginWithGoogle();
    await pumpEventQueue();
    final trip = s.trips.activeTrip;

    s.history.checkout(
      shopName: 'Pepito Market',
      itemsByTrip: {
        trip.id: [(price: '45,000', currency: 'IDR', toMYR: 12.5), (price: '43,888', currency: 'IDR', toMYR: 7.45)],
      },
    );

    final shop = store.shopsByUser['uid-google']!.values.single;
    final checkout = store.checkoutsByUser['uid-google']!.values.single;
    final record = store.historyByUser['uid-google']!.values.single;
    expect((shop.name, shop.tripId, shop.country), ('Pepito Market', trip.id, 'ID'));
    expect((checkout.shopId, checkout.items.length), (shop.id, 2));
    expect(checkout.totalMYR, closeTo(19.95, 1e-9));
    expect((record.shopId, record.checkoutId, record.isPurchase), (shop.id, checkout.id, true));
    final rate = store.rates[record.rateId]!;
    expect((rate.base, rate.target, rate.rate), ('MYR', 'IDR', record.rate));
    expect(store.profiles['uid-google']!['homeCurrency'], 'MYR');

    // Deleting the trip takes its shops and checkouts with it.
    s.trips.createTrip(name: 'Bangkok', country: 'TH', currency: 'THB', budget: 300, endsAt: DateTime(2026, 12, 20));
    expect(store.tripsByUser['uid-google']!.values.last.endsAt, DateTime(2026, 12, 20));
    s.history.removeTrip(trip.id);
    s.trips.deleteTrip(trip.id);
    expect(store.shopsByUser['uid-google'], isEmpty);
    expect(store.checkoutsByUser['uid-google'], isEmpty);
    s.dispose();
  });

  test('Home rate list can add and remove currencies', () {
    final s = testServices();
    s.settings.homeRates = ['SGD', 'IDR'];
    s.settings.toggleHomeRate('SAR');
    s.settings.toggleHomeRate('SGD');
    expect(s.settings.homeRates, ['IDR', 'SAR']);
    s.dispose();
  });

  test('rate history downloads each day once and keeps the order', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      final day = RegExp(r'\d{4}-\d{2}-(\d{2})').firstMatch(request.url.toString())!.group(1)!;
      return http.Response(
        jsonEncode({
          'myr': {'php': 15 + int.parse(day) / 100},
        }),
        200,
      );
    });
    final history = RateHistoryService(client: client);
    final week = await history.series('PHP', TrendRange.week);
    expect(week, hasLength(7));
    expect(week.first.date.isBefore(week.last.date), isTrue);
    final before = calls;
    await history.series('PHP', TrendRange.week);
    expect(calls, before, reason: 'cached days are not downloaded again');
  });

  group('1D graph', () {
    // Quotes every 15 minutes over the last few hours.
    http.Response chart(double rate) {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final times = [for (var i = 8; i >= 0; i--) now - i * 900 - now % 900];
      return http.Response(
        jsonEncode({
          'chart': {
            'result': [
              {
                'timestamp': times,
                'indicators': {
                  'quote': [
                    {
                      'close': [for (var i = 0; i < times.length; i++) i == 3 ? null : rate + i / 100],
                    },
                  ],
                },
              },
            ],
          },
        }),
        200,
      );
    }

    test('follows the rate through the day, oldest first', () async {
      final client = MockClient((request) async {
        if (request.url.path.endsWith('MYRPHP=X')) return chart(15.5);
        return http.Response('{}', 404);
      });
      final day = await RateHistoryService(client: client).series('PHP', TrendRange.day);
      expect(day, hasLength(8), reason: 'the empty quote is skipped');
      expect(day.first.date.isBefore(day.last.date), isTrue);
      expect(day.last.perMyr, closeTo(15.58, 1e-9));
    });

    test('works pairs out through the US dollar when not quoted directly', () async {
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('MYRUSD=X')) return chart(0.25);
        if (path.endsWith('USDSAR=X')) return chart(4);
        return http.Response('{"chart":{"result":null}}', 404);
      });
      final day = await RateHistoryService(client: client).series('SAR', TrendRange.day);
      expect(day, isNotEmpty);
      expect(day.first.perMyr, closeTo(0.25 * 4, 1e-9));
    });
  });
}
