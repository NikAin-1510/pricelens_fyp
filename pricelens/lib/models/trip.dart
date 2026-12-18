/// A trip (or shopping folder) with its own RM budget envelope.
class Trip {
  final String id;
  final String name;

  /// ISO country code, e.g. "ID", "TH".
  final String country;
  final String currency;
  final double budget;
  final DateTime startedAt;

  /// Last day of the trip, if the user set one.
  final DateTime? endsAt;
  final bool isActive;

  const Trip({
    required this.id,
    required this.name,
    required this.country,
    required this.currency,
    required this.budget,
    required this.startedAt,
    required this.isActive,
    this.endsAt,
  });

  /// [endsAt] is a function so it can be cleared: `endsAt: () => null`.
  Trip copyWith({
    String? name,
    String? country,
    String? currency,
    double? budget,
    bool? isActive,
    DateTime? Function()? endsAt,
  }) => Trip(
    id: id,
    name: name ?? this.name,
    country: country ?? this.country,
    currency: currency ?? this.currency,
    budget: budget ?? this.budget,
    startedAt: startedAt,
    isActive: isActive ?? this.isActive,
    endsAt: endsAt == null ? this.endsAt : endsAt(),
  );
}

extension TripMap on Trip {
  Map<String, Object?> toMap() => {
    'name': name,
    'country': country,
    'currency': currency,
    'budget': budget,
    'startedAt': startedAt,
    'endsAt': endsAt,
    'isActive': isActive,
  };

  /// [map] dates must already be [DateTime].
  static Trip fromMap(String id, Map<String, Object?> map) => Trip(
    id: id,
    name: map['name'] as String? ?? 'My Trip',
    country: map['country'] as String? ?? 'MY',
    currency: map['currency'] as String? ?? 'MYR',
    budget: (map['budget'] as num?)?.toDouble() ?? 0,
    startedAt: map['startedAt'] as DateTime? ?? DateTime.now(),
    endsAt: map['endsAt'] as DateTime?,
    isActive: map['isActive'] as bool? ?? false,
  );
}
