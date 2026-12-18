/// The exchange rate used for a saved record: units of [target] per 1
/// [base] on one day. One document per currency per day, shared by every
/// record converted with it.
class ExchangeRate {
  final String id;
  final String base;
  final String target;
  final double rate;

  /// Where the rate came from, e.g. "open.er-api.com".
  final String? source;
  final DateTime fetchedAt;

  const ExchangeRate({
    required this.id,
    required this.base,
    required this.target,
    required this.rate,
    required this.source,
    required this.fetchedAt,
  });

  /// e.g. "MYR_PHP_2026-11-12".
  static String idFor(String base, String target, DateTime day) =>
      '${base}_${target}_${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
}

extension ExchangeRateMap on ExchangeRate {
  Map<String, Object?> toMap() => {
    'base': base,
    'target': target,
    'rate': rate,
    'source': source,
    'fetchedAt': fetchedAt,
  };
}
