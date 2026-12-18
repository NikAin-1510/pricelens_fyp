/// One scanned or keyed-in item waiting in the self-cashier cart.
class CartItem {
  final String id;

  /// Price as shown on the tag, already formatted (e.g. "45,000").
  final String originalPrice;
  final String originalCurrency;

  /// Price in MYR at the latest rate.
  final double convertedPrice;

  /// Trip whose budget this item is deducted from at checkout.
  final String tripId;
  final DateTime timestamp;

  const CartItem({
    required this.id,
    required this.originalPrice,
    required this.originalCurrency,
    required this.convertedPrice,
    required this.tripId,
    required this.timestamp,
  });

  /// [originalPrice] as a number, or 0 if it cannot be read.
  double get amount => double.tryParse(originalPrice.replaceAll(',', '')) ?? 0;

  CartItem copyWith({String? tripId, double? convertedPrice}) => CartItem(
    id: id,
    originalPrice: originalPrice,
    originalCurrency: originalCurrency,
    convertedPrice: convertedPrice ?? this.convertedPrice,
    tripId: tripId ?? this.tripId,
    timestamp: timestamp,
  );
}
