import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/currency_data.dart';
import '../data/user_store.dart';
import '../models/trip.dart';
import 'auth_service.dart';
import 'settings_service.dart';

/// Trips act as budget folders. Exactly one trip is selected as active;
/// new scans, cart items and expenses go to it by default.
///
/// Logged-in users' trips are saved in their account. Guests get one
/// starter trip that is gone when the app closes.
class TripService extends ChangeNotifier {
  static const double minBudget = 50;
  static const double starterBudget = 500;
  static const String starterTripId = 'trip-starter';

  final AuthService _auth;
  final UserStore _store;
  final SettingsService _settings;

  late List<Trip> _trips = [_starterTrip()];
  String _activeTripId = starterTripId;
  String? _uid;
  StreamSubscription<List<Trip>>? _sub;
  int _counter = 0;
  String? _savedHome;
  bool _loaded = false;
  bool _profileRead = false;

  TripService(this._auth, this._store, this._settings) {
    _auth.addListener(_onAuthChanged);
    _settings.addListener(_saveHomeCurrency);
    _onAuthChanged();
  }

  /// Keeps the account's home currency in step with the setting.
  void _saveHomeCurrency() {
    final uid = _uid, home = _settings.homeCurrency;
    if (uid == null || home == _savedHome) return;
    _savedHome = home;
    _store.saveProfile(uid, {'homeCurrency': home});
  }

  List<Trip> get trips => List.unmodifiable(_trips);

  /// False until a logged-in user's trips have arrived from their account.
  bool get isLoaded => _loaded;
  String get activeTripId => activeTrip.id;
  Trip get activeTrip => _trips.firstWhere((t) => t.id == _activeTripId, orElse: () => _trips.last);

  /// Countries a new trip can be created for.
  List<Destination> get destinations => CurrencyData.destinations;

  String flagOf(Trip trip) => CurrencyData.flagOfCountry(trip.country);

  String flagOfCountry(String country) => CurrencyData.flagOfCountry(country);

  /// Trips whose name or country matches [query] (case-insensitive).
  List<Trip> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return trips;
    return _trips
        .where((t) => t.name.toLowerCase().contains(q) || CurrencyData.countryName(t.country).toLowerCase().contains(q))
        .toList();
  }

  Trip? byId(String id) {
    for (final t in _trips) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// [id] if that trip still exists, otherwise the active trip. Used for
  /// cart items whose trip was deleted.
  String orActive(String id) => byId(id) != null ? id : activeTripId;

  void setActiveTrip(String id) {
    _activeTripId = id;
    _markActive();
    notifyListeners();
    final uid = _uid;
    if (uid != null) _store.saveProfile(uid, {'activeTripId': id});
  }

  /// Flags the selected trip as active and every other one as past, so the
  /// labels match the trip that new scans and expenses go to. Waits until
  /// both the trips and the saved selection have arrived.
  void _markActive() {
    if (_uid != null && (!_loaded || !_profileRead)) return;
    final activeId = activeTripId;
    final uid = _uid;
    final marked = <Trip>[];
    for (final t in _trips) {
      final active = t.id == activeId;
      if (t.isActive == active) {
        marked.add(t);
        continue;
      }
      final fixed = t.copyWith(isActive: active);
      if (uid != null) _store.saveTrip(uid, fixed);
      marked.add(fixed);
    }
    _trips = marked;
  }

  /// Creates a new active trip; every other trip becomes a past trip.
  Trip createTrip({
    required String name,
    required String country,
    required String currency,
    required double budget,
    DateTime? endsAt,
  }) {
    _counter++;
    final trip = Trip(
      id: 'trip-${DateTime.now().millisecondsSinceEpoch}-$_counter',
      name: name,
      country: country,
      currency: currency,
      budget: budget,
      startedAt: DateTime.now(),
      endsAt: endsAt,
      isActive: true,
    );
    final before = _trips;
    _trips = [for (final t in _trips) t.copyWith(isActive: false), trip];
    _activeTripId = trip.id;
    // Saved before anyone is told, so totals written for it have a trip to go on.
    final uid = _uid;
    if (uid != null) {
      for (final t in before.where((t) => t.isActive)) {
        _store.saveTrip(uid, t.copyWith(isActive: false));
      }
      _store.saveTrip(uid, trip);
      _store.saveProfile(uid, {'activeTripId': trip.id});
    }
    notifyListeners();
    return trip;
  }

  /// Fixes a trip's name, country (and its currency), budget or end date.
  void updateTrip(
    String id, {
    required String name,
    required String country,
    required String currency,
    required double budget,
    DateTime? endsAt,
  }) => _replace(
    id,
    (t) =>
        t.copyWith(name: name, country: country, currency: currency, budget: math.max(0, budget), endsAt: () => endsAt),
  );

  /// Removes a trip. The last trip cannot be deleted: budgets always need a
  /// trip to go to. Returns false when nothing was deleted.
  bool deleteTrip(String id) {
    if (_trips.length <= 1 || byId(id) == null) return false;
    final wasActive = activeTripId == id;
    _trips = _trips.where((t) => t.id != id).toList();
    if (wasActive) {
      // The newest remaining trip takes over.
      final next = _trips.last;
      _trips = [for (final t in _trips) t.id == next.id ? t.copyWith(isActive: true) : t];
      _activeTripId = next.id;
    }
    notifyListeners();
    final uid = _uid;
    if (uid != null) {
      _store.deleteTrip(uid, id);
      if (wasActive) {
        _store.saveTrip(uid, activeTrip);
        _store.saveProfile(uid, {'activeTripId': activeTrip.id});
      }
    }
    return true;
  }

  void setBudget(String id, double budget) => _replace(id, (t) => t.copyWith(budget: budget < 0 ? 0 : budget));

  void _replace(String id, Trip Function(Trip) change) {
    _trips = [for (final t in _trips) t.id == id ? change(t) : t];
    notifyListeners();
    final uid = _uid, trip = byId(id);
    if (uid != null && trip != null) _store.saveTrip(uid, trip);
  }

  /// A first trip in the country the user is in (or was last in).
  Trip _starterTrip() {
    final currency = _settings.detectedCurrency;
    return Trip(
      id: starterTripId,
      name: 'My Trip',
      country: CurrencyData.countryCodeOf(currency),
      currency: currency,
      budget: starterBudget,
      startedAt: DateTime.now(),
      isActive: true,
    );
  }

  void _onAuthChanged() {
    final uid = _auth.user?.uid;
    if (uid == _uid) return;
    _uid = uid;
    _sub?.cancel();
    _sub = null;
    _trips = [_starterTrip()];
    _activeTripId = starterTripId;
    _savedHome = null;
    _loaded = false;
    _profileRead = false;
    if (uid != null) {
      _sub = _store.trips(uid).listen((trips) => _onTrips(uid, trips));
      _saveHomeCurrency();
      _store.profile(uid).then((profile) {
        if (uid != _uid) return;
        _profileRead = true;
        final saved = profile?['activeTripId'];
        if (saved is String) _activeTripId = saved;
        _markActive();
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void _onTrips(String uid, List<Trip> trips) {
    if (uid != _uid) return;
    if (trips.isEmpty) {
      // New account: save the starter trip so budgets have somewhere to go.
      final starter = _starterTrip();
      _store.saveTrip(uid, starter);
      _store.saveProfile(uid, {'name': _auth.user?.name, 'email': _auth.user?.email, 'activeTripId': starter.id});
      _trips = [starter];
    } else {
      _trips = trips;
    }
    _loaded = true;
    _markActive();
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _auth.removeListener(_onAuthChanged);
    _settings.removeListener(_saveHomeCurrency);
    super.dispose();
  }
}
