/// A price read from a price tag (simulated now, OCR later).
class DetectedPrice {
  /// Price as printed on the tag, e.g. "45,000".
  final String originalPrice;
  final String currency;

  const DetectedPrice({required this.originalPrice, required this.currency});

  double get amount => double.tryParse(originalPrice.replaceAll(',', '')) ?? 0;

  bool sameAs(DetectedPrice? other) =>
      other != null && other.originalPrice == originalPrice && other.currency == currency;
}
