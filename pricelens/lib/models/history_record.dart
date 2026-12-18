/// How a history record was created.
enum RecordKind {
  /// Price tag scanned with the camera (price check only).
  price,

  /// Price keyed in with the manual calculator (price check only).
  manual,

  /// Cash expense added from Insights (deducts the budget).
  manualExpense,

  /// Cart checkout (deducts the budget).
  cashier,
}

class HistoryRecord {
  final String id;

  /// Display label, e.g. "Rp 45,000" or "Coco Mart · 4 items".
  final String from;
  final String fromCurrency;
  final double toMYR;
  final DateTime timestamp;
  final String country;
  final RecordKind kind;

  /// Purchases deduct the trip budget; price checks don't.
  final bool isPurchase;
  final String? shop;
  final String tripId;

  /// Amount in [fromCurrency] as typed, for entries that can be edited.
  final double? amount;

  /// The exchange rate used: its document id and units of [fromCurrency]
  /// per 1 MYR. Null for MYR.
  final String? rateId;
  final double? rate;

  /// The shop and checkout a cart purchase came from.
  final String? shopId;
  final String? checkoutId;

  const HistoryRecord({
    required this.id,
    required this.from,
    required this.fromCurrency,
    required this.toMYR,
    required this.timestamp,
    required this.country,
    required this.kind,
    required this.isPurchase,
    required this.tripId,
    this.shop,
    this.amount,
    this.rateId,
    this.rate,
    this.shopId,
    this.checkoutId,
  });

  HistoryRecord copyWith({
    String? from,
    String? fromCurrency,
    double? toMYR,
    String? shop,
    String? tripId,
    double? amount,
  }) => HistoryRecord(
    id: id,
    from: from ?? this.from,
    fromCurrency: fromCurrency ?? this.fromCurrency,
    toMYR: toMYR ?? this.toMYR,
    timestamp: timestamp,
    country: country,
    kind: kind,
    isPurchase: isPurchase,
    tripId: tripId ?? this.tripId,
    shop: shop ?? this.shop,
    amount: amount ?? this.amount,
    rateId: rateId,
    rate: rate,
    shopId: shopId,
    checkoutId: checkoutId,
  );

  /// The same record converted with another rate (null for MYR).
  HistoryRecord withRate(String? rateId, double? rate) => HistoryRecord(
    id: id,
    from: from,
    fromCurrency: fromCurrency,
    toMYR: toMYR,
    timestamp: timestamp,
    country: country,
    kind: kind,
    isPurchase: isPurchase,
    tripId: tripId,
    shop: shop,
    amount: amount,
    rateId: rateId,
    rate: rate,
    shopId: shopId,
    checkoutId: checkoutId,
  );
}

extension HistoryRecordMap on HistoryRecord {
  Map<String, Object?> toMap() => {
    'from': from,
    'fromCurrency': fromCurrency,
    'toMYR': toMYR,
    'timestamp': timestamp,
    'country': country,
    'kind': kind.name,
    'isPurchase': isPurchase,
    'shop': shop,
    'tripId': tripId,
    'amount': amount,
    'rateId': rateId,
    'rate': rate,
    'shopId': shopId,
    'checkoutId': checkoutId,
  };

  /// [map] dates must already be [DateTime].
  static HistoryRecord fromMap(String id, Map<String, Object?> map) => HistoryRecord(
    id: id,
    from: map['from'] as String? ?? '',
    fromCurrency: map['fromCurrency'] as String? ?? 'MYR',
    toMYR: (map['toMYR'] as num?)?.toDouble() ?? 0,
    timestamp: map['timestamp'] as DateTime? ?? DateTime.now(),
    country: map['country'] as String? ?? '',
    kind: RecordKind.values.asNameMap()[map['kind']] ?? RecordKind.price,
    isPurchase: map['isPurchase'] as bool? ?? false,
    shop: map['shop'] as String?,
    tripId: map['tripId'] as String? ?? '',
    amount: (map['amount'] as num?)?.toDouble(),
    rateId: map['rateId'] as String?,
    rate: (map['rate'] as num?)?.toDouble(),
    shopId: map['shopId'] as String?,
    checkoutId: map['checkoutId'] as String?,
  );
}
