import 'package:flutter/widgets.dart';

import '../data/auth_source.dart';
import '../data/user_store.dart';
import 'auth_service.dart';
import 'cart_service.dart';
import 'history_service.dart';
import 'location_service.dart';
import 'rate_history_service.dart';
import 'rates_api.dart';
import 'rates_service.dart';
import 'scan_service.dart';
import 'settings_service.dart';
import 'speech_service.dart';
import 'theme_service.dart';
import 'trip_service.dart';

/// Creates and owns every service. Screens reach them through
/// [AppServices.of] and rebuild with a ListenableBuilder.
class AppServices {
  final ThemeService theme = ThemeService();
  final SettingsService settings = SettingsService();
  final RatesService rates;
  final RateHistoryService rateHistory = RateHistoryService();
  final ScanService scanner = ScanService();
  final SpeechService speech = SpeechService();
  late final CartService cart;
  late final AuthService auth;
  late final TripService trips;
  late final HistoryService history;
  late final LocationService location;

  /// Uses Firebase unless other sources are given (tests pass in-memory ones).
  AppServices({AuthSource? authSource, UserStore? store, CountryLocator? locator, RatesApi? ratesApi})
    : rates = RatesService(api: ratesApi) {
    cart = CartService(rates);
    final userStore = store ?? FirestoreUserStore();
    auth = AuthService(authSource ?? FirebaseAuthSource());
    location = LocationService(settings, locator: locator);
    trips = TripService(auth, userStore, settings);
    history = HistoryService(auth, settings, trips, userStore, rates);
  }

  static AppServices of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppServicesScope>();
    assert(scope != null, 'No AppServicesScope found in context');
    return scope!.services;
  }

  void dispose() {
    scanner.dispose();
    speech.stop();
    history.dispose();
    trips.dispose();
    location.dispose();
    rates.dispose();
    rateHistory.close();
    for (final ChangeNotifier s in [theme, auth, settings, cart]) {
      s.dispose();
    }
  }
}

class AppServicesScope extends InheritedWidget {
  final AppServices services;

  const AppServicesScope({super.key, required this.services, required super.child});

  @override
  bool updateShouldNotify(AppServicesScope oldWidget) => services != oldWidget.services;
}
