import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/currency_data.dart';

/// How far back the rate graph goes. 1D follows the rate through the
/// day; the others use one rate per day.
enum TrendRange {
  day('1D', 1, 1),
  week('7D', 7, 1),
  month('1M', 30, 2),
  year('1Y', 365, 14);

  final String label;
  final int days;

  /// Days between points, so longer ranges stay easy to read.
  final int step;

  const TrendRange(this.label, this.days, this.step);
}

/// One point of the graph: units of a currency per 1 MYR at [date].
typedef RatePoint = ({DateTime date, double perMyr});

/// Past exchange rates from FXRatesAPI (free, no key needed). Every day's
/// rates are kept on the device, so each date is downloaded once.
class RateHistoryService {
  static const String _cacheKey = 'rate_history';
  static const int _keepDays = 400;
  static const Duration _retryAfter = Duration(minutes: 10);

  final http.Client _client = http.Client();
  final Map<String, Map<String, double>> _days = {};
  final Map<String, Future<void>> _loading = {};
  final Map<String, DateTime> _asked = {};
  ({DateTime at, Map<DateTime, Map<String, double>> hours})? _intraday;
  Future<Map<DateTime, Map<String, double>>?>? _loadingHours;
  Future<void>? _restored;

  /// Rates of [currency] over [range], oldest first. Days that could not
  /// be downloaded (for example offline) are left out.
  Future<List<RatePoint>> series(String currency, TrendRange range) async {
    final code = currency.toLowerCase();
    if (range == TrendRange.day) {
      final hours = await _hourly(code);
      if (hours.length >= 2) return hours;
    }
    await (_restored ??= _restore());
    final today = DateTime.now();
    final dates = [
      for (var back = range.days; back >= 1; back -= range.step) DateTime(today.year, today.month, today.day - back),
    ];
    final missing = [
      for (final d in dates)
        if (!_days.containsKey(_key(d))) d,
    ];
    if (missing.isNotEmpty) await _downloadDays(missing.first, dates.last);
    return [
      for (final d in dates)
        if (_days[_key(d)]?[code] case final rate?) (date: d, perMyr: rate),
    ];
  }

  /// The last 24 hours, one rate per hour. Kept for 10 minutes; when it
  /// cannot be refreshed the hours loaded before are used.
  Future<List<RatePoint>> _hourly(String code) async {
    final kept = _intraday;
    if (kept == null || DateTime.now().difference(kept.at) >= _retryAfter) {
      final fresh = await (_loadingHours ??= _downloadHours().whenComplete(() {
        _loadingHours = null;
      }));
      if (fresh != null && fresh.length >= 2) _intraday = (at: DateTime.now(), hours: fresh);
    }
    final since = DateTime.now().subtract(const Duration(hours: 24));
    final hours = _intraday?.hours ?? const <DateTime, Map<String, double>>{};
    final times = hours.keys.where((t) => t.isAfter(since)).toList()..sort();
    return [
      for (final t in times)
        if (hours[t]![code] case final rate?) (date: t, perMyr: rate),
    ];
  }

  Future<Map<DateTime, Map<String, double>>?> _downloadHours() async {
    final now = DateTime.now().toUtc();
    final rates = await _timeseries({
      'start_date': _iso(now.subtract(const Duration(hours: 24))),
      'end_date': _iso(now),
      'accuracy': 'hour',
    });
    if (rates == null) return null;
    return {for (final MapEntry(:key, :value) in rates.entries) DateTime.parse(key).toLocal(): value};
  }

  /// Downloads every day from [from] to [to] in one request (the end date
  /// FXRatesAPI is given is not included, so it asks for one day more).
  Future<void> _downloadDays(DateTime from, DateTime to) {
    final range = '${_key(from)}..${_key(to)}';
    final asked = _asked[range];
    if (asked != null && DateTime.now().difference(asked) < _retryAfter) return Future.value();
    return _loading[range] ??=
        () async {
          _asked[range] = DateTime.now();
          final rates = await _timeseries({
            'start_date': _key(from),
            'end_date': _key(DateTime(to.year, to.month, to.day + 1)),
          });
          if (rates == null) {
            _asked.remove(range);
            return;
          }
          for (final MapEntry(:key, :value) in rates.entries) {
            _days[key.substring(0, 10)] = value;
          }
          _save();
        }().whenComplete(() {
          _loading.remove(range);
        });
  }

  /// FXRatesAPI timeseries: rates of every supported currency per 1 MYR,
  /// keyed by the time each was recorded. Null when it cannot be loaded.
  Future<Map<String, Map<String, double>>?> _timeseries(Map<String, String> query) async {
    try {
      final uri = Uri.https('api.fxratesapi.com', '/timeseries', {
        ...query,
        'base': 'MYR',
        'currencies': CurrencyData.codes.join(','),
      });
      final response = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (json['success'] != true) return null;
      return {
        for (final MapEntry(:key, :value) in (json['rates'] as Map<String, dynamic>).entries)
          key: {
            for (final MapEntry(key: c, value: v) in (value as Map<String, dynamic>).entries)
              if (v case final num n when n > 0) c.toLowerCase(): n.toDouble(),
          },
      };
    } catch (_) {
      return null;
    }
  }

  Future<void> _restore() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_cacheKey);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in data.entries) {
        _days[key] = {for (final e in (value as Map<String, dynamic>).entries) e.key: (e.value as num).toDouble()};
      }
    } catch (_) {
      // A broken cache is simply downloaded again.
    }
  }

  void _save() {
    final oldest = _key(DateTime.now().subtract(const Duration(days: _keepDays)));
    _days.removeWhere((day, _) => day.compareTo(oldest) < 0);
    final json = jsonEncode(_days);
    SharedPreferences.getInstance().then((p) => p.setString(_cacheKey, json)).catchError((Object _) => false);
  }

  static String _iso(DateTime utc) => '${_key(utc)}T${utc.hour.toString().padLeft(2, '0')}:00:00Z';

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void close() => _client.close();
}
