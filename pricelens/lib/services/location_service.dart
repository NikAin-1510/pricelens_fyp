import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../data/currency_data.dart';
import 'settings_service.dart';

/// Finds the country the phone is in and returns its ISO code, e.g. "TH".
typedef CountryLocator = Future<String?> Function();

/// Detects the local currency from GPS. While GPS detection is on, the
/// foreign currency follows the country the user is in; picking a
/// currency by hand turns it off.
class LocationService extends ChangeNotifier {
  final SettingsService _settings;
  final CountryLocator _locate;

  String? _country;
  bool _detecting = false;
  String? _problem;
  bool _wasGps;
  bool _disposed = false;

  LocationService(this._settings, {CountryLocator? locator})
    : _locate = locator ?? gpsCountry,
      _wasGps = _settings.gps {
    _settings.addListener(_onSettings);
    if (_settings.gps) detect();
  }

  /// Country code found by the last detection.
  String? get country => _country;
  bool get detecting => _detecting;

  /// Why the last detection failed, if it did.
  String? get problem => _problem;

  /// True when the user is in their home country (no foreign currency).
  bool get atHome => _country != null && CurrencyData.currencyOfCountry(_country!) == CurrencyData.home;

  Future<void> detect() async {
    if (_detecting) return;
    _detecting = true;
    _problem = null;
    notifyListeners();
    try {
      final code = await _locate();
      if (_disposed) return;
      if (code == null) {
        _problem = 'Location unavailable';
      } else {
        _country = code;
        final currency = CurrencyData.currencyOfCountry(code);
        if (currency == null) {
          _problem = 'No supported currency here';
        } else if (currency != CurrencyData.home && _settings.gps) {
          _settings.detectedCurrency = currency;
        }
      }
    } catch (_) {
      _problem = 'Location unavailable';
    }
    _detecting = false;
    if (!_disposed) notifyListeners();
  }

  /// Picks a currency by hand and stops following GPS.
  void pickManually(String currency) {
    _settings.gps = false;
    _settings.detectedCurrency = currency;
  }

  void _onSettings() {
    if (_settings.gps == _wasGps) return;
    _wasGps = _settings.gps;
    if (_settings.gps) detect();
  }

  /// Device GPS, then a free reverse-geocoding service for the country.
  static Future<String?> gpsCountry() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;

    Position? position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
      );
    } catch (_) {
      if (!kIsWeb) position = await Geolocator.getLastKnownPosition();
    }
    if (position == null) return null;

    final uri = Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client', {
      'latitude': '${position.latitude}',
      'longitude': '${position.longitude}',
      'localityLanguage': 'en',
    });
    final response = await http.get(uri).timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    final code = (jsonDecode(response.body) as Map<String, dynamic>)['countryCode'];
    return code is String && code.isNotEmpty ? code.toUpperCase() : null;
  }

  @override
  void dispose() {
    _disposed = true;
    _settings.removeListener(_onSettings);
    super.dispose();
  }
}
