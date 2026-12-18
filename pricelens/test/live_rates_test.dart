import 'package:flutter_test/flutter_test.dart';
import 'package:pricelens/data/currency_data.dart';
import 'package:pricelens/services/rates_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Returns whatever rate of rupiah the test sets.
class _FakeRatesApi extends RatesApi {
  double idr = 4000;
  DateTime updatedAt = DateTime.now();
  int calls = 0;

  @override
  Future<RatesSnapshot?> fetch(List<String> codes) async {
    calls++;
    return RatesSnapshot(perMyr: {...CurrencyData.fallbackRates, 'IDR': idr}, updatedAt: updatedAt, source: 'test');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockOnline();
  });

  test('cart prices follow the live rate', () async {
    final api = _FakeRatesApi();
    final s = testServices(ratesApi: api);
    await pumpEventQueue();
    s.cart.add(originalPrice: '40,000', originalCurrency: 'IDR', convertedPrice: 10, tripId: 't');
    s.cart.add(originalPrice: '5.00', originalCurrency: 'MYR', convertedPrice: 5, tripId: 't');
    expect(s.cart.totalMYR, 15);

    api
      ..idr = 5000
      ..updatedAt = DateTime.now();
    await s.rates.refresh();
    expect(s.cart.items.first.convertedPrice, 8);
    expect(s.cart.totalMYR, 13);
    s.dispose();
  });

  test('an older backup rate never replaces a newer one', () async {
    final api = _FakeRatesApi();
    final s = testServices(ratesApi: api);
    await pumpEventQueue();
    expect(s.rates.live, isTrue);

    api
      ..idr = 9999
      ..updatedAt = DateTime.now().subtract(const Duration(hours: 12));
    await s.rates.refresh();
    expect(s.rates.rateOf('IDR')!.rate, 4000);
    s.dispose();
  });

  test('daily rates are not called live', () async {
    final api = _FakeRatesApi()..updatedAt = DateTime.now().subtract(const Duration(hours: 12));
    final s = testServices(ratesApi: api);
    await pumpEventQueue();
    expect(s.rates.rateOf('IDR')!.rate, 4000);
    expect(s.rates.live, isFalse);
    s.dispose();
  });

  testWidgets('rates are downloaded every 2 minutes, but not in the background', (tester) async {
    final api = _FakeRatesApi();
    final s = testServices(ratesApi: api);
    await tester.pump();
    await tester.pump();
    final start = api.calls;
    await tester.pump(const Duration(minutes: 2));
    expect(api.calls, start + 1);

    s.rates.pause();
    await tester.pump(const Duration(minutes: 6));
    expect(api.calls, start + 1);

    s.rates.resume();
    await tester.pump(const Duration(minutes: 2));
    expect(api.calls, start + 2);
    s.dispose();
  });
}
