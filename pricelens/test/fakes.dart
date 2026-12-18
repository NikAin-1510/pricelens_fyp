import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pricelens/data/auth_source.dart';
import 'package:pricelens/data/user_store.dart';
import 'package:pricelens/models/app_user.dart';
import 'package:pricelens/models/auth_exception.dart';
import 'package:pricelens/models/checkout.dart';
import 'package:pricelens/models/exchange_rate.dart';
import 'package:pricelens/models/history_record.dart';
import 'package:pricelens/models/shop.dart';
import 'package:pricelens/models/trip.dart';
import 'package:pricelens/services/app_services.dart';
import 'package:pricelens/services/rates_api.dart';

/// Services backed by memory instead of Firebase and GPS.
AppServices testServices({
  MemoryAuthSource? auth,
  MemoryUserStore? store,
  String? country = 'ID',
  RatesApi? ratesApi,
}) => AppServices(
  authSource: auth ?? MemoryAuthSource(),
  store: store ?? MemoryUserStore(),
  locator: () async => country,
  ratesApi: ratesApi,
);

/// Makes the device report a Wi-Fi connection.
void mockOnline() => TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
  const MethodChannel('dev.fluttercommunity.plus/connectivity'),
  (call) async => ['wifi'],
);

/// Accounts kept in memory, with Firebase-style rules.
class MemoryAuthSource implements AuthSource {
  final Map<String, ({String uid, String name, String password})> _accounts = {};
  final StreamController<AppUser?> _changes = StreamController<AppUser?>.broadcast();
  AppUser? _user;

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> get changes async* {
    yield _user;
    yield* _changes.stream;
  }

  @override
  Future<AppUser> register({required String name, required String email, required String password}) async {
    final key = email.toLowerCase();
    if (_accounts.containsKey(key)) throw const AuthException('An account with this email already exists.');
    _accounts[key] = (uid: 'uid-${_accounts.length + 1}', name: name, password: password);
    return _signIn(key);
  }

  @override
  Future<AppUser> login({required String email, required String password}) async {
    final key = email.toLowerCase();
    final account = _accounts[key];
    if (account == null || account.password != password) throw const AuthException('Wrong email or password.');
    return _signIn(key);
  }

  @override
  Future<AppUser> loginWithGoogle() async {
    const key = 'traveller@gmail.com';
    _accounts.putIfAbsent(key, () => (uid: 'uid-google', name: 'Traveller', password: ''));
    return _signIn(key, google: true);
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> logout() async => _emit(null);

  AppUser _signIn(String email, {bool google = false}) {
    final a = _accounts[email]!;
    return _emit(AppUser(uid: a.uid, name: a.name, email: email, viaGoogle: google))!;
  }

  AppUser? _emit(AppUser? user) {
    _user = user;
    _changes.add(user);
    return user;
  }
}

/// Per-user documents kept in memory, like Firestore collections.
class MemoryUserStore implements UserStore {
  final Map<String, Map<String, Object?>> profiles = {};
  final Map<String, Map<String, Trip>> tripsByUser = {};
  final Map<String, Map<String, HistoryRecord>> historyByUser = {};
  final Map<String, Map<String, Shop>> shopsByUser = {};
  final Map<String, Map<String, Checkout>> checkoutsByUser = {};
  final Map<String, ExchangeRate> rates = {};
  final StreamController<String> _changed = StreamController<String>.broadcast();

  @override
  Future<Map<String, Object?>?> profile(String uid) async => profiles[uid];

  @override
  void saveProfile(String uid, Map<String, Object?> fields) => (profiles[uid] ??= {}).addAll(fields);

  @override
  Stream<List<Trip>> trips(String uid) =>
      _watch(uid, () => (tripsByUser[uid] ?? {}).values.toList()..sort((a, b) => a.startedAt.compareTo(b.startedAt)));

  @override
  void saveTrip(String uid, Trip trip) {
    (tripsByUser[uid] ??= {})[trip.id] = trip;
    _changed.add(uid);
  }

  @override
  void deleteTrip(String uid, String tripId) {
    tripsByUser[uid]?.remove(tripId);
    _changed.add(uid);
  }

  @override
  Stream<List<HistoryRecord>> history(String uid) =>
      _watch(uid, () => (historyByUser[uid] ?? {}).values.toList()..sort((a, b) => b.timestamp.compareTo(a.timestamp)));

  @override
  void saveRecord(String uid, HistoryRecord record) {
    (historyByUser[uid] ??= {})[record.id] = record;
    _changed.add(uid);
  }

  @override
  void deleteRecords(String uid, Iterable<String> ids) {
    final remove = ids.toSet();
    historyByUser[uid]?.removeWhere((id, _) => remove.contains(id));
    _changed.add(uid);
  }

  @override
  void saveShop(String uid, Shop shop) => (shopsByUser[uid] ??= {})[shop.id] = shop;

  @override
  void saveCheckout(String uid, Checkout checkout) => (checkoutsByUser[uid] ??= {})[checkout.id] = checkout;

  @override
  void deleteTripData(String uid, String tripId) {
    shopsByUser[uid]?.removeWhere((_, s) => s.tripId == tripId);
    checkoutsByUser[uid]?.removeWhere((_, c) => c.tripId == tripId);
  }

  @override
  void saveRate(ExchangeRate rate) => rates[rate.id] = rate;

  Stream<T> _watch<T>(String uid, T Function() read) async* {
    yield read();
    yield* _changed.stream.where((u) => u == uid).map((_) => read());
  }
}
