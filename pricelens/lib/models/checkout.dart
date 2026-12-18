/// One item paid for at checkout.
typedef CheckoutItem = ({String price, String currency, double toMYR});

/// A confirmed shopping cart: what was bought, where, and the total
/// deducted from the trip budget.
class Checkout {
  final String id;
  final String tripId;
  final String? shopId;
  final List<CheckoutItem> items;
  final double totalMYR;
  final DateTime createdAt;

  const Checkout({
    required this.id,
    required this.tripId,
    required this.shopId,
    required this.items,
    required this.totalMYR,
    required this.createdAt,
  });
}

extension CheckoutMap on Checkout {
  Map<String, Object?> toMap() => {
    'tripId': tripId,
    'shopId': shopId,
    'itemCount': items.length,
    'items': [
      for (final i in items) {'price': i.price, 'currency': i.currency, 'toMYR': i.toMYR},
    ],
    'totalMYR': totalMYR,
    'createdAt': createdAt,
  };

  /// [map] dates must already be [DateTime].
  static Checkout fromMap(String id, Map<String, Object?> map) => Checkout(
    id: id,
    tripId: map['tripId'] as String? ?? '',
    shopId: map['shopId'] as String?,
    items: [
      for (final i in (map['items'] as List? ?? const []).cast<Map<String, dynamic>>())
        (
          price: i['price'] as String? ?? '',
          currency: i['currency'] as String? ?? '',
          toMYR: (i['toMYR'] as num?)?.toDouble() ?? 0,
        ),
    ],
    totalMYR: (map['totalMYR'] as num?)?.toDouble() ?? 0,
    createdAt: map['createdAt'] as DateTime? ?? DateTime.now(),
  );
}
