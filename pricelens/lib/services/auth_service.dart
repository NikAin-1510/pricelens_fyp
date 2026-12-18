import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/auth_source.dart';
import '../models/app_user.dart';
import '../models/auth_exception.dart';

export '../models/auth_exception.dart';

/// Guest by default. Registered users keep history, trips and budgets.
///
/// The session is remembered on the device, so whoever logged in last is
/// still logged in when the app opens again, until they log out.
class AuthService extends ChangeNotifier {
  static const int minPasswordLength = 6;
  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final AuthSource _source;
  final Completer<void> _ready = Completer<void>();
  StreamSubscription<AppUser?>? _sub;
  AppUser? _user;

  AuthService(this._source) {
    _user = _source.currentUser;
    _sub = _source.changes.listen((user) {
      _user = user;
      if (!_ready.isCompleted) _ready.complete();
      notifyListeners();
    });
  }

  AppUser? get user => _user;
  bool get isGuest => _user == null;

  /// Completes once the saved session has been restored (or found empty).
  Future<void> get ready => _ready.future;

  static bool isValidEmail(String email) => _emailPattern.hasMatch(email.trim());

  Future<void> register({required String name, required String email, required String password}) async {
    if (name.trim().isEmpty) throw const AuthException('Please enter your name.');
    _checkEmail(email);
    if (password.length < minPasswordLength) {
      throw const AuthException('Password must be at least $minPasswordLength characters.');
    }
    _set(await _source.register(name: name.trim(), email: email.trim(), password: password));
  }

  Future<void> login({required String email, required String password}) async {
    _checkEmail(email);
    if (password.isEmpty) throw const AuthException('Please enter your password.');
    _set(await _source.login(email: email.trim(), password: password));
  }

  Future<void> loginWithGoogle() async => _set(await _source.loginWithGoogle());

  /// Emails a link for choosing a new password.
  Future<void> sendPasswordReset(String email) async {
    _checkEmail(email);
    await _source.sendPasswordReset(email.trim());
  }

  Future<void> logout() async {
    await _source.logout();
    _set(null);
  }

  void _checkEmail(String email) {
    if (!isValidEmail(email)) throw const AuthException('Please enter a valid email address.');
  }

  void _set(AppUser? user) {
    _user = user;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
