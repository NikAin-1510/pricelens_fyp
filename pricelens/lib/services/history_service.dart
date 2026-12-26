import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/currency_data.dart';
import '../data/user_store.dart';
import '../models/checkout.dart';
import '../models/history_record.dart';
import '../models/shop.dart';
import '../models/trip.dart';
import 'auth_service.dart';
import 'rates_service.dart';
import 'settings_service.dart';
import 'trip_service.dart';

/// Saved conversions and purchases. Only registered users keep history,
/// stored in their account; guests never store records.
class HistoryService extends ChangeNotifier {
  final AuthService _auth;
  final SettingsService _settings;
  final TripService _trips;
  final UserStore _store;
  final RatesService _rates;

  List<HistoryRecord> _records = [];
  String? _uid;
  StreamSubscription<List<HistoryRecord>>? _sub;
  int _counter = 0;
  bool _loaded = false;

  /// Trip totals last written to the account, so unchanged ones are skipped.
  final Map<String, Map<String, Object?>> _summaries = {};

  HistoryService(this._auth, this._settings, this._trips, this._store, this._rates) {
    _auth.addListener(_onAuthChanged);
    _settings.addListener(_applyRetention);
    _trips.addListener(_saveSummaries);
    _onAuthChanged();
  }

  /// Newest first.
  List<HistoryRecord> get records => List.unmodifiable(_records);

  List<HistoryRecord> purchasesOf(String tripId) => _records.where((r) => r.tripId == tripId && r.isPurchase).toList();

  /// Total RM deducted from a trip's budget (checkouts + manual expenses).
  double spentOn(String tripId) => purchasesOf(tripId).fold(0.0, (sum, r) => sum + r.toMYR);

  DateTime lastActivityOf(Trip trip) {
    DateTime? latest;
    for (final r in _records) {
      if (r.tripId == trip.id && (latest == null || r.timestamp.isAfter(latest))) {
        latest = r.timestamp;
      }
    }
    return latest ?? trip.startedAt;
  }

  /// Saves a record; returns null for guests (nothing is saved).
  HistoryRecord? add({
    required String from,
    required String fromCurrency,
    required double toMYR,
    required String country,
    required RecordKind kind,
    String? shop,
    String? tripId,
    double? amount,
    String? shopId,
    String? checkoutId,
    DateTime? timestamp,
  }) {
    final uid = _uid;
    if (uid == null) return null;
    _counter++;
    final now = DateTime.now();
    final rate = _rateFor(fromCurrency);
    final record = HistoryRecord(
      id: 'rec-${now.millisecondsSinceEpoch}-$_counter',
      from: from,
      fromCurrency: fromCurrency,
      toMYR: toMYR,
      timestamp: timestamp ?? now,
      country: country,
      kind: kind,
      isPurchase: kind == RecordKind.cashier || kind == RecordKind.manualExpense,
      shop: shop,
      tripId: tripId ?? _trips.activeTripId,
      amount: amount,
      rate: rate,
      shopId: shopId,
      checkoutId: checkoutId,
    );
    _records = [record, ..._records];
    // A back-dated expense goes to its place in the newest-first list.
    if (timestamp != null) _sortNewestFirst();
    notifyListeners();
    _store.saveRecord(uid, record);
    return record;
  }

  /// Saves a confirmed cart: the shop, the checkout with its items, and one
  /// purchase per trip that deducts that trip's budget. Returns false for
  /// guests (nothing is saved).
  bool checkout({required String shopName, required Map<String, List<CheckoutItem>> itemsByTrip}) {
    final uid = _uid;
    if (uid == null) return false;
    final now = DateTime.now();
    for (final MapEntry(key: tripId, value: items) in itemsByTrip.entries) {
      if (items.isEmpty) continue;
      // A cart mixing currencies is recorded in ringgit, the currency of its total.
      final currency = items.every((i) => i.currency == items.first.currency)
          ? items.first.currency
          : CurrencyData.home;
      final country = CurrencyData.countryCodeOf(items.first.currency);
      Shop? shop;
      if (shopName.isNotEmpty) {
        shop = Shop(id: Shop.idFor(tripId, shopName), tripId: tripId, name: shopName, country: country, createdAt: now);
        _store.saveShop(uid, shop);
      }
      _counter++;
      final checkout = Checkout(
        id: 'checkout-${now.millisecondsSinceEpoch}-$_counter',
        tripId: tripId,
        shopId: shop?.id,
        items: items,
        totalMYR: items.fold(0.0, (sum, i) => sum + i.toMYR),
        createdAt: now,
      );
      _store.saveCheckout(uid, checkout);
      add(
        from: '${shopName.isEmpty ? 'Cart' : shopName} · ${items.length} item${items.length == 1 ? '' : 's'}',
        fromCurrency: currency,
        toMYR: checkout.totalMYR,
        country: CurrencyData.countryOf(items.first.currency),
        kind: RecordKind.cashier,
        shop: shopName.isEmpty ? null : shopName,
        tripId: tripId,
        shopId: shop?.id,
        checkoutId: checkout.id,
      );
    }
    return true;
  }

  /// Saves a corrected entry (name, amount, currency or trip).
  void update(HistoryRecord record) {
    final before = _records.where((r) => r.id == record.id).firstOrNull;
    final uid = _uid;
    if (uid != null && before != null && before.fromCurrency != record.fromCurrency) {
      // A new currency means today's rate for it was used.
      record = record.withRate(_rateFor(record.fromCurrency));
    }
    _records = [for (final r in _records) r.id == record.id ? record : r];
    if (before != null && before.timestamp != record.timestamp) _sortNewestFirst();
    notifyListeners();
    if (uid != null) _store.saveRecord(uid, record);
  }

  void _sortNewestFirst() => _records.sort((a, b) => b.timestamp.compareTo(a.timestamp));

  /// Deletes every entry that belongs to a trip.
  void removeTrip(String tripId) {
    final uid = _uid;
    if (uid != null) _store.deleteTripData(uid, tripId);
    final ids = [
      for (final r in _records)
        if (r.tripId == tripId) r.id,
    ];
    if (ids.isEmpty) return;
    _records = _records.where((r) => r.tripId != tripId).toList();
    notifyListeners();
    if (uid != null) _store.deleteRecords(uid, ids);
  }

  /// Today's rate of [currency] per 1 MYR, kept on the record so it shows
  /// which rate converted it. Null for MYR or unknown rates.
  double? _rateFor(String currency) {
    if (currency == CurrencyData.home) return null;
    final perMyr = _rates.rateOf(currency)?.rate;
    return perMyr == null || perMyr <= 0 ? null : perMyr;
  }

  void remove(String id) {
    _records = _records.where((r) => r.id != id).toList();
    notifyListeners();
    final uid = _uid;
    if (uid != null) _store.deleteRecords(uid, [id]);
  }

  void _onAuthChanged() {
    final uid = _auth.user?.uid;
    if (uid == _uid) return;
    _uid = uid;
    _sub?.cancel();
    _sub = null;
    _records = [];
    _loaded = false;
    _summaries.clear();
    if (uid != null) {
      _sub = _store.history(uid).listen((records) {
        if (uid != _uid) return;
        _records = records;
        _loaded = true;
        _applyRetention(notify: false);
        notifyListeners();
        _saveSummaries();
      });
    }
    notifyListeners();
  }

  /// Keeps each trip's totals on the trip itself (spent, purchases, scans
  /// and last activity), so they can be read without adding up history.
  void _saveSummaries() {
    final uid = _uid;
    if (uid == null || !_loaded || !_trips.isLoaded) return;
    for (final trip in _trips.trips) {
      final records = _records.where((r) => r.tripId == trip.id);
      final summary = <String, Object?>{
        'spentMYR': double.parse(spentOn(trip.id).toStringAsFixed(2)),
        'purchaseCount': records.where((r) => r.isPurchase).length,
        'scanCount': records.where((r) => r.kind == RecordKind.price).length,
        'lastActivity': lastActivityOf(trip),
      };
      if (mapEquals(_summaries[trip.id], summary)) continue;
      _summaries[trip.id] = summary;
      _store.saveTripSummary(uid, trip.id, summary);
    }
  }

  /// Auto-clear: delete price checks older than the retention period.
  /// Purchases are kept, because the trip budgets are worked out from them.
  void _applyRetention({bool notify = true}) {
    final uid = _uid;
    if (uid == null || !_settings.autoClear || _records.isEmpty) return;
    final cutoff = DateTime.now().subtract(Duration(days: _settings.retentionDays));
    bool expired(HistoryRecord r) => !r.isPurchase && r.timestamp.isBefore(cutoff);
    final old = [
      for (final r in _records)
        if (expired(r)) r.id,
    ];
    if (old.isEmpty) return;
    _records = _records.where((r) => !expired(r)).toList();
    _store.deleteRecords(uid, old);
    if (notify) notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _auth.removeListener(_onAuthChanged);
    _settings.removeListener(_applyRetention);
    _trips.removeListener(_saveSummaries);
    super.dispose();
  }
}
