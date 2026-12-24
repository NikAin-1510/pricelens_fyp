import 'dart:convert';

import 'package:http/http.dart' as http;

/// Rates downloaded from a free exchange-rate API.
class RatesSnapshot {
  /// Units of each currency per 1 MYR, keyed by currency code.
  final Map<String, double> perMyr;

  /// When the provider last updated these rates.
  final DateTime updatedAt;

  /// Provider name, shown in the app as attribution.
  final String source;

  const RatesSnapshot({required this.perMyr, required this.updatedAt, required this.source});
}

/// Downloads MYR exchange rates. Both providers are free and need no API key:
///  1. OpenDOSM (open.dosm.gov.my) — main source: Bank Negara Malaysia's
///     official middle rates, published at 9 am, 12 pm and 5 pm on working days.
///  2. FXRatesAPI — backup, new rates every minute. Also fills in the
///     currencies OpenDOSM does not list or rounds too much (e.g. the dong).
class RatesApi {
  static const Duration _timeout = Duration(seconds: 8);

  /// OpenDOSM publishes one table per Bank Negara release, by hour.
  static const Map<String, int> _bnmReleases = {
    'exchangerates_daily_1700': 17,
    'exchangerates_daily_1200': 12,
    'exchangerates_daily_0900': 9,
  };

  final http.Client _client = http.Client();

  /// Returns rates for [codes], or null if both providers failed.
  Future<RatesSnapshot?> fetch(List<String> codes) async {
    final official = await _try(() => _openDosm(codes));
    if (official == null) return _try(() => _fxRatesApi(codes));

    final missing = [
      for (final c in codes)
        if (!official.perMyr.containsKey(c)) c,
    ];
    if (missing.isEmpty) return official;
    final extra = await _try(() => _fxRatesApi(missing));
    if (extra == null) return official;
    return RatesSnapshot(
      perMyr: {...official.perMyr, ...extra.perMyr},
      updatedAt: official.updatedAt,
      source: 'OpenDOSM + FXRatesAPI',
    );
  }

  Future<RatesSnapshot?> _try(Future<RatesSnapshot?> Function() provider) async {
    try {
      return await provider();
    } catch (_) {
      // Network or format problem: the caller falls back.
      return null;
    }
  }

  /// The newest Bank Negara release on OpenDOSM. Rates there are MYR per 1
  /// unit, so they are turned around to units per 1 MYR. Currencies it does
  /// not list, or gives with fewer than 3 significant digits, are left out.
  Future<RatesSnapshot?> _openDosm(List<String> codes) async {
    final releases = await Future.wait([
      for (final MapEntry(key: id, value: hour) in _bnmReleases.entries)
        _try(() async {
          final rows = await _getJson(
            'https://api.data.gov.my/data-catalogue/?id=$id&filter=middle@rate_type&sort=-date&limit=1',
          );
          if (rows is! List || rows.isEmpty) return null;
          final row = rows.first as Map<String, dynamic>;
          final day = DateTime.parse(row['date'] as String);
          // Bank Negara publishes in Malaysian time (UTC+8).
          final at = DateTime.utc(day.year, day.month, day.day, hour - 8).toLocal();
          final perMyr = <String, double>{};
          for (final code in codes) {
            final value = row[code.toLowerCase()];
            if (value is num && value > 0 && _significantDigits(value) >= 3) perMyr[code] = 1 / value;
          }
          return RatesSnapshot(perMyr: perMyr, updatedAt: at, source: 'OpenDOSM');
        }),
    ]);
    RatesSnapshot? newest;
    for (final r in releases) {
      if (r != null && r.perMyr.isNotEmpty && (newest == null || r.updatedAt.isAfter(newest.updatedAt))) newest = r;
    }
    return newest;
  }

  Future<RatesSnapshot?> _fxRatesApi(List<String> codes) async {
    final json = await _getJson('https://api.fxratesapi.com/latest?base=MYR&currencies=${codes.join(',')}');
    if (json is! Map<String, dynamic> || json['success'] != true) return null;
    final rates = json['rates'] as Map<String, dynamic>;
    final perMyr = <String, double>{};
    for (final code in codes) {
      final value = rates[code];
      if (value is! num || value <= 0) return null;
      perMyr[code] = value.toDouble();
    }
    final seconds = json['timestamp'] as int;
    return RatesSnapshot(
      perMyr: perMyr,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      source: 'FXRatesAPI',
    );
  }

  /// 0.000225 has 3, 0.00016 only 2.
  static int _significantDigits(num value) =>
      value.toString().replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+'), '').length;

  Future<Object?> _getJson(String url) async {
    final response = await _client.get(Uri.parse(url)).timeout(_timeout);
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}', Uri.parse(url));
    return jsonDecode(response.body);
  }

  void close() => _client.close();
}
