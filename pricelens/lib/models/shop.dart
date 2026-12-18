/// A shop visited on a trip, named at checkout.
class Shop {
  final String id;
  final String tripId;
  final String name;

  /// ISO country code, e.g. "ID".
  final String country;
  final DateTime createdAt;

  const Shop({
    required this.id,
    required this.tripId,
    required this.name,
    required this.country,
    required this.createdAt,
  });

  /// The same shop name on the same trip is the same shop.
  static String idFor(String tripId, String name) {
    final slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return 'shop-$tripId-${slug.isEmpty ? 'unnamed' : slug}';
  }
}

extension ShopMap on Shop {
  Map<String, Object?> toMap() => {'tripId': tripId, 'name': name, 'country': country, 'createdAt': createdAt};

  /// [map] dates must already be [DateTime].
  static Shop fromMap(String id, Map<String, Object?> map) => Shop(
    id: id,
    tripId: map['tripId'] as String? ?? '',
    name: map['name'] as String? ?? '',
    country: map['country'] as String? ?? '',
    createdAt: map['createdAt'] as DateTime? ?? DateTime.now(),
  );
}
