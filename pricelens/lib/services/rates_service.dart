import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/currency_data.dart';
import '../models/currency_rate.dart';
import 'rates_api.dart';

/// Exchange rates per 1 MYR.
///
/// On start the last saved rates are loaded from the device, then fresh
/// rates are downloaded whenever the phone is online (at start, when the
/// connection comes back, when the app is reopened, and every 2 minutes
/// while it is on screen). Offline, the saved rates are used; on a first
/// launch without internet, the built-in rates are used.
class RatesService extends ChangeNotifier {
  /// The free provider allows about 60 downloads an hour.
  static const Duration refreshInterval = Duration(minutes: 2);

  /// Rates older than this are no longer called live.
  static const Duration _liveFor = Duration(minutes: 10);
  static const String _cacheKey = 'rates_cache';

  final RatesApi _api;
  final Connectivity _connectivity = Connectivity();

  Map<String, double> _perMyr = CurrencyData.fallbackRates;
  DateTime? _updatedAt;
  String? _source;
  bool _online = true;
  bool _refreshing = false;
  bool _paused = false;
  bool _disposed = false;
  DateTime? _lastTry;
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connection;

  RatesService({RatesApi? api}) : _api = api ?? RatesApi() {
    _start();
  }

  /// Foreign currencies with their current rate (home currency excluded).
  List<CurrencyRate> get rates => [
    for (final c in CurrencyData.currencies)
      if (c.code != CurrencyData.home)
        CurrencyRate(currency: c.code, rate: _perMyr[c.code]!, flag: c.flag, name: c.name),
  ];

  /// Home currency first, then every foreign currency.
  List<String> get allCurrencies => CurrencyData.codes;

  /// Whether the device has a network connection.
  bool get online => _online;

  /// Whether the rates in use are only minutes old. False when offline or
  /// when only a daily provider could be reached.
  bool get live {
    final updated = _updatedAt;
    return _online && updated != null && DateTime.now().difference(updated) < _liveFor;
  }

  /// True while a download is in progress.
  bool get refreshing => _refreshing;

  /// When the provider last updated the rates in use; null for built-in rates.
  DateTime? get updatedAt => _updatedAt;

  /// Name of the rate provider, for attribution; null for built-in rates.
  String? get source => _source;

  CurrencyRate? rateOf(String currency) {
    for (final r in rates) {
      if (r.currency == currency) return r;
    }
    return null;
  }

  String symbolOf(String currency) => CurrencyData.symbolOf(currency);
  String flagOf(String currency) => CurrencyData.flagOf(currency);
  String nameOf(String currency) => CurrencyData.nameOf(currency);
  String countryOf(String currency) => CurrencyData.countryOf(currency);

  double convertToMYR(double amount, String currency) {
    if (amount <= 0) return 0;
    final rate = _perMyr[currency];
    return rate == null ? amount : amount / rate;
  }

  double convertFromMYR(double myr, String currency) {
    final rate = _perMyr[currency];
    return rate == null ? myr : myr * rate;
  }

  /// Downloads fresh rates. Returns false if offline or every provider failed.
  Future<bool> refresh() async {
    if (_refreshing) return false;
    _refreshing = true;
    _lastTry = DateTime.now();
    _notify();
    final snapshot = await _api.fetch(CurrencyData.codes);
    _refreshing = false;
    // A backup provider may be behind the rates already in use.
    final current = _updatedAt;
    if (snapshot != null && (current == null || !snapshot.updatedAt.isBefore(current))) {
      _apply(snapshot.perMyr, snapshot.updatedAt, snapshot.source);
      await _saveCache();
    }
    _notify();
    return snapshot != null;
  }

  /// Stops the automatic downloads while the app is in the background.
  void pause() => _paused = true;

  /// Starts them again, catching up straight away if one was missed.
  void resume() {
    _paused = false;
    final last = _lastTry;
    final due = last == null || DateTime.now().difference(last) >= refreshInterval;
    if (_online && due) {
      refresh();
    } else {
      _notify();
    }
  }

  Future<void> _start() async {
    await _loadCache();
    try {
      _online = _hasNetwork(await _connectivity.checkConnectivity());
      _connection = _connectivity.onConnectivityChanged.listen((results) {
        final wasOnline = _online;
        _online = _hasNetwork(results);
        _notify();
        if (_online && !wasOnline) refresh();
      });
    } catch (_) {
      // No connectivity info on this platform: assume online and just try.
    }
    if (_disposed) return;
    _notify();
    _timer = Timer.periodic(refreshInterval, (_) {
      if (_online && !_paused) refresh();
    });
    if (_online) await refresh();
  }

  static bool _hasNetwork(List<ConnectivityResult> results) => results.any((r) => r != ConnectivityResult.none);

  void _apply(Map<String, double> perMyr, DateTime updatedAt, String source) {
    _perMyr = {...CurrencyData.fallbackRates, ...perMyr};
    _updatedAt = updatedAt;
    _source = source;
  }

  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _apply(
        (json['perMyr'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toDouble())),
        DateTime.fromMillisecondsSinceEpoch(json['updatedAt'] as int),
        json['source'] as String,
      );
      _notify();
    } catch (_) {
      // Missing or unreadable cache: keep the built-in rates.
    }
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode({'perMyr': _perMyr, 'updatedAt': _updatedAt!.millisecondsSinceEpoch, 'source': _source}),
      );
    } catch (_) {
      // Saving is best effort; the rates are still used for this session.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _connection?.cancel();
    _api.close();
    super.dispose();
  }
}
