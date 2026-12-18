import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/currency_data.dart';

/// App settings, saved on the device so they survive a restart.
class SettingsService extends ChangeNotifier {
  /// Foreign currency at the current location (GPS or picked by hand).
  String _detectedCurrency = 'IDR';

  /// The user's own currency that prices are converted into.
  String _homeCurrency = 'MYR';
  bool _gps = true;
  bool _autoClear = true;
  int _retentionDays = 30;
  bool _visionSupport = false;
  bool _readAloud = false;
  bool _dyslexiaFont = false;
  bool _colorBlindSafe = false;

  /// Currencies listed under "Exchange rates" on Home, in the user's order.
  List<String> _homeRates = [
    for (final c in CurrencyData.codes)
      if (c != CurrencyData.home) c,
  ];

  SharedPreferences? _prefs;

  SettingsService() {
    _load();
  }

  String get detectedCurrency => _detectedCurrency;
  String get homeCurrency => _homeCurrency;
  bool get gps => _gps;
  bool get autoClear => _autoClear;
  int get retentionDays => _retentionDays;

  /// Low vision: bigger and bolder text with stronger contrast.
  bool get visionSupport => _visionSupport;

  /// Speaks each scanned price and its value automatically.
  bool get readAloud => _readAloud;

  /// Uses the OpenDyslexic font with wider spacing.
  bool get dyslexiaFont => _dyslexiaFont;

  /// Colour-blind friendly palette: few colours, blue and orange instead
  /// of red and green.
  bool get colorBlindSafe => _colorBlindSafe;

  List<String> get homeRates => List.unmodifiable(_homeRates);

  set homeRates(List<String> value) => _update('homeRates', () => _homeRates = List.of(value));

  /// Adds [code] to the Home list, or removes it if it is already there.
  void toggleHomeRate(String code) =>
      homeRates = _homeRates.contains(code) ? (List.of(_homeRates)..remove(code)) : [..._homeRates, code];

  set detectedCurrency(String value) => _update('detectedCurrency', () => _detectedCurrency = value);
  set homeCurrency(String value) => _update('homeCurrency', () => _homeCurrency = value);
  set gps(bool value) => _update('gps', () => _gps = value);
  set autoClear(bool value) => _update('autoClear', () => _autoClear = value);
  set retentionDays(int value) => _update('retentionDays', () => _retentionDays = value);
  set visionSupport(bool value) => _update('visionSupport', () => _visionSupport = value);
  set readAloud(bool value) => _update('readAloud', () => _readAloud = value);
  set dyslexiaFont(bool value) => _update('dyslexiaFont', () => _dyslexiaFont = value);
  set colorBlindSafe(bool value) => _update('colorBlindSafe', () => _colorBlindSafe = value);

  Future<void> _load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      _detectedCurrency = p.getString('detectedCurrency') ?? _detectedCurrency;
      _homeCurrency = p.getString('homeCurrency') ?? _homeCurrency;
      _gps = p.getBool('gps') ?? _gps;
      _autoClear = p.getBool('autoClear') ?? _autoClear;
      _retentionDays = p.getInt('retentionDays') ?? _retentionDays;
      _visionSupport = p.getBool('visionSupport') ?? _visionSupport;
      _readAloud = p.getBool('readAloud') ?? _readAloud;
      _dyslexiaFont = p.getBool('dyslexiaFont') ?? _dyslexiaFont;
      _colorBlindSafe = p.getBool('colorBlindSafe') ?? _colorBlindSafe;
      final saved = p.getStringList('homeRates');
      if (saved != null) _homeRates = saved.where(CurrencyData.codes.contains).toList();
      notifyListeners();
    } catch (_) {
      // No storage available: keep the defaults for this session.
    }
  }

  void _update(String key, VoidCallback change) {
    change();
    notifyListeners();
    final p = _prefs;
    if (p == null) return;
    final value = switch (key) {
      'detectedCurrency' => _detectedCurrency,
      'homeCurrency' => _homeCurrency,
      'gps' => _gps,
      'autoClear' => _autoClear,
      'retentionDays' => _retentionDays,
      'visionSupport' => _visionSupport,
      'readAloud' => _readAloud,
      'dyslexiaFont' => _dyslexiaFont,
      'colorBlindSafe' => _colorBlindSafe,
      'homeRates' => _homeRates,
      _ => null,
    };
    switch (value) {
      case bool v:
        p.setBool(key, v);
      case int v:
        p.setInt(key, v);
      case String v:
        p.setString(key, v);
      case List<String> v:
        p.setStringList(key, v);
    }
  }
}
