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

  /// Days between points, so longer ranges stay quick to download.
  final int step;

  const TrendRange(this.label, this.days, this.step);
}

/// One point of the graph: units of a currency per 1 MYR at [date].
typedef RatePoint = ({DateTime date, double perMyr});

/// Past exchange rates from the free currency-api (no key needed). Every
/// day's rates are kept on the device, so each date is downloaded once.
class RateHistoryService {
  static const String _cacheKey = 'rate_history';
  static const int _keepDays = 400;

  final http.Client _client;
  final Map<String, Map<String, double>> _days = {};
  final Map<String, Future<Map<String, double>?>> _loading = {};
  final Map<String, ({DateTime at, List<RatePoint> points})> _intraday = {};
  Future<void>? _restored;

  RateHistoryService({http.Client? client}) : _client = client ?? http.Client();

  /// Rates of [currency] over [range], oldest first. Days that could not
  /// be downloaded (for example offline) are left out.
  Future<List<RatePoint>> series(String currency, TrendRange range) async {
    if (range == TrendRange.day) {
      final hours = await _hourly(currency);
      if (hours.length >= 2) return hours;
    }
    await (_restored ??= _restore());
    final today = DateTime.now();
    final dates = [
      for (var back = range.days; back >= 1; back -= range.step) DateTime(today.year, today.month, today.day - back),
    ];
    final results = await Future.wait(dates.map(_day));
    _save();
    final code = currency.toLowerCase();
    return [
      for (var i = 0; i < dates.length; i++)
        if (results[i]?[code] case final rate?) (date: dates[i], perMyr: rate),
    ];
  }

  /// The last 24 hours in 15 minute steps. Pairs the market does not
  /// quote directly are worked out through the US dollar. Kept for 10
  /// minutes; empty when it cannot be loaded (the graph then uses days).
  Future<List<RatePoint>> _hourly(String currency) async {
    final code = currency.toUpperCase();
    final kept = _intraday[code];
    if (kept != null && DateTime.now().difference(kept.at).inMinutes < 10) return kept.points;
    var points = await _quotes('MYR$code');
    if (points.length < 2 && code != 'USD') {
      final results = await Future.wait([_quotes('MYRUSD'), _quotes('USD$code')]);
      final perUsd = {for (final p in results[1]) p.date: p.perMyr};
      points = [
        for (final p in results[0])
          if (perUsd[p.date] case final r?) (date: p.date, perMyr: p.perMyr * r),
      ];
    }
    final since = DateTime.now().subtract(const Duration(hours: 24));
    points = [
      for (final p in points)
        if (p.date.isAfter(since)) p,
    ];
    if (points.length >= 2) {
      _intraday[code] = (at: DateTime.now(), points: points);
      return points;
    }
    // Could not be refreshed: keep what was loaded before.
    return [
      for (final p in kept?.points ?? const <RatePoint>[])
        if (p.date.isAfter(since)) p,
    ];
  }

  Future<List<RatePoint>> _quotes(String pair) async {
    try {
      final response = await _client
          .get(Uri.parse('https://query1.finance.yahoo.com/v8/finance/chart/$pair=X?range=2d&interval=15m'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return const [];
      final result = (jsonDecode(response.body)['chart']['result'] as List).first as Map<String, dynamic>;
      final times = result['timestamp'] as List;
      final closes = (result['indicators']['quote'] as List).first['close'] as List;
      return [
        for (var i = 0; i < times.length && i < closes.length; i++)
          if (closes[i] case final num v when v > 0)
            (date: DateTime.fromMillisecondsSinceEpoch((times[i] as int) * 1000), perMyr: v.toDouble()),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<Map<String, double>?> _day(DateTime date) {
    final key = _key(date);
    final cached = _days[key];
    if (cached != null) return Future.value(cached);
    return _loading[key] ??= _download(key).whenComplete(() {
      _loading.remove(key);
    });
  }

  Future<Map<String, double>?> _download(String day) async {
    for (final url in [
      'https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@$day/v1/currencies/myr.min.json',
      'https://$day.currency-api.pages.dev/v1/currencies/myr.min.json',
    ]) {
      try {
        final response = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
        if (response.statusCode != 200) continue;
        final all = (jsonDecode(response.body) as Map<String, dynamic>)['myr'] as Map<String, dynamic>;
        final rates = {
          for (final c in CurrencyData.codes)
            if (all[c.toLowerCase()] case final num v) c.toLowerCase(): v.toDouble(),
        };
        return _days[day] = rates;
      } catch (_) {
        // Try the next mirror.
      }
    }
    return null;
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

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void close() => _client.close();
}
