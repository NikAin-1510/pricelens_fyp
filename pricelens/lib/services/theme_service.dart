import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light is the default; dark switches to the "Aurora" look. The choice is
/// remembered on the device.
class ThemeService extends ChangeNotifier {
  static const String _key = 'darkMode';
  bool _isDark = false;

  ThemeService() {
    SharedPreferences.getInstance()
        .then((p) {
          final saved = p.getBool(_key);
          if (saved != null && saved != _isDark) {
            _isDark = saved;
            notifyListeners();
          }
        })
        .catchError((Object _) {});
  }

  bool get isDark => _isDark;

  void toggle() {
    _isDark = !_isDark;
    notifyListeners();
    SharedPreferences.getInstance().then((p) => p.setBool(_key, _isDark)).catchError((Object _) => false);
  }
}
