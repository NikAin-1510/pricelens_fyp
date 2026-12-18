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

/// Downloads MYR exchange rates. All providers are free and need no API key:
///  1. FXRatesAPI — main source, new rates every minute.
///  2. ExchangeRate-API open access (open.er-api.com) — backup, daily rates.
///  3. fawazahmed0 Currency API (via jsDelivr) — second backup, daily rates.
class RatesApi {
  static const Duration _timeout = Duration(seconds: 8);

  final http.Client _client;

  RatesApi({http.Client? client}) : _client = client ?? http.Client();

  /// Returns rates for [codes], or null if every provider failed.
  Future<RatesSnapshot?> fetch(List<String> codes) async {
    for (final provider in [_fxRatesApi, _exchangeRateApi, _fawazahmedApi]) {
      try {
        final snapshot = await provider(codes);
        if (snapshot != null) return snapshot;
      } catch (_) {
        // Network or format problem: try the next provider.
      }
    }
    return null;
  }

  Future<RatesSnapshot?> _fxRatesApi(List<String> codes) async {
    final json = await _getJson('https://api.fxratesapi.com/latest?base=MYR&currencies=${codes.join(',')}');
    if (json['success'] != true) return null;
    final rates = json['rates'] as Map<String, dynamic>;
    final seconds = json['timestamp'] as int;
    return _snapshot(codes, (code) => rates[code], DateTime.fromMillisecondsSinceEpoch(seconds * 1000), 'FXRatesAPI');
  }

  Future<RatesSnapshot?> _exchangeRateApi(List<String> codes) async {
    final json = await _getJson('https://open.er-api.com/v6/latest/MYR');
    if (json['result'] != 'success') return null;
    final rates = json['rates'] as Map<String, dynamic>;
    final seconds = json['time_last_update_unix'] as int;
    return _snapshot(
      codes,
      (code) => rates[code],
      DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      'ExchangeRate-API',
    );
  }

  Future<RatesSnapshot?> _fawazahmedApi(List<String> codes) async {
    final json = await _getJson('https://cdn.jsdelivr.net/npm/@fawazahmed0/currency-api@latest/v1/currencies/myr.json');
    final rates = json['myr'] as Map<String, dynamic>;
    return _snapshot(
      codes,
      (code) => rates[code.toLowerCase()],
      DateTime.parse(json['date'] as String),
      'Currency API',
    );
  }

  Future<Map<String, dynamic>> _getJson(String url) async {
    final response = await _client.get(Uri.parse(url)).timeout(_timeout);
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}', Uri.parse(url));
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Keeps only the currencies the app supports; null if any is missing.
  RatesSnapshot? _snapshot(
    List<String> codes,
    Object? Function(String code) rateOf,
    DateTime updatedAt,
    String source,
  ) {
    final perMyr = <String, double>{};
    for (final code in codes) {
      final value = rateOf(code);
      if (value is! num || value <= 0) return null;
      perMyr[code] = value.toDouble();
    }
    return RatesSnapshot(perMyr: perMyr, updatedAt: updatedAt, source: source);
  }

  void close() => _client.close();
}
