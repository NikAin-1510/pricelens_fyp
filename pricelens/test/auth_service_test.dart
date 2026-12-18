import 'package:flutter_test/flutter_test.dart';
import 'package:pricelens/models/history_record.dart';
import 'package:pricelens/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<String> errorOf(Future<void> Function() action) async {
    try {
      await action();
      return 'no error';
    } on AuthException catch (e) {
      return e.message;
    }
  }

  test('register, log out, then log in with the same account', () async {
    final auth = AuthService(MemoryAuthSource());
    await auth.register(name: 'Aina', email: 'aina@example.com', password: 'secret1');
    expect(auth.isGuest, isFalse);

    await auth.logout();
    expect(auth.isGuest, isTrue);

    await auth.login(email: 'aina@example.com', password: 'secret1');
    expect(auth.user!.name, 'Aina');
  });

  test('checks input before asking the server', () async {
    final auth = AuthService(MemoryAuthSource());
    expect(
      await errorOf(() => auth.register(name: ' ', email: 'a@example.com', password: 'secret1')),
      contains('name'),
    );
    expect(
      await errorOf(() => auth.register(name: 'B', email: 'not-an-email', password: 'secret1')),
      contains('valid email'),
    );
    expect(
      await errorOf(() => auth.register(name: 'B', email: 'b@example.com', password: '123')),
      contains('at least'),
    );
    expect(await errorOf(() => auth.login(email: 'b@example.com', password: '')), contains('password'));
    expect(await errorOf(() => auth.sendPasswordReset('b@example.com')), 'no error');
  });

  test('the last account stays signed in when the app opens again', () async {
    final source = MemoryAuthSource();
    await AuthService(source).register(name: 'Aina', email: 'aina@example.com', password: 'secret1');

    final reopened = AuthService(source);
    await reopened.ready;
    expect(reopened.user?.email, 'aina@example.com');
  });

  test('history is kept in the account and comes back after logging in again', () async {
    final store = MemoryUserStore();
    final services = testServices(store: store);
    await services.auth.loginWithGoogle();
    await pumpEventQueue();

    expect(services.auth.user!.viaGoogle, isTrue);
    services.history.add(
      from: 'Rp 45,000',
      fromCurrency: 'IDR',
      toMYR: 10.19,
      country: 'Indonesia',
      kind: RecordKind.price,
    );
    expect(store.historyByUser['uid-google'], hasLength(1));
    expect(store.tripsByUser['uid-google'], hasLength(1), reason: 'a starter trip is saved for a new account');

    await services.auth.logout();
    await pumpEventQueue();
    expect(services.history.records, isEmpty, reason: 'guests see nothing');
    expect(services.history.add(from: 'x', fromCurrency: 'IDR', toMYR: 1, country: '', kind: RecordKind.price), isNull);

    await services.auth.loginWithGoogle();
    await pumpEventQueue();
    expect(services.history.records.single.from, 'Rp 45,000');
    services.dispose();
  });
}
