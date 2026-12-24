import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[a-zA-Z]{2,}$');

  /// Common misspellings of email providers and what was meant.
  static const Map<String, String> _domainTypos = {
    'gmial.com': 'gmail.com',
    'gamil.com': 'gmail.com',
    'gmai.com': 'gmail.com',
    'gmail.co': 'gmail.com',
    'gmail.con': 'gmail.com',
    'gnail.com': 'gmail.com',
    'yaho.com': 'yahoo.com',
    'yahoo.co': 'yahoo.com',
    'hotmial.com': 'hotmail.com',
    'hotmail.co': 'hotmail.com',
    'outlok.com': 'outlook.com',
    'iclod.com': 'icloud.com',
  };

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
    await _checkDomain(email.trim());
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

  /// Changes the password of an email account. The current password is
  /// asked again so nobody else can change it on an unlocked phone.
  Future<void> changePassword({required String current, required String next, required String confirm}) async {
    if (current.isEmpty) throw const AuthException('Please enter your current password.');
    if (next.length < minPasswordLength) {
      throw const AuthException('New password must be at least $minPasswordLength characters.');
    }
    if (next != confirm) throw const AuthException('The new passwords do not match.');
    if (next == current) throw const AuthException('The new password must be different from the current one.');
    await _source.changePassword(current: current, next: next);
  }

  Future<void> logout() async {
    await _source.logout();
    _set(null);
  }

  void _checkEmail(String email) {
    if (!isValidEmail(email)) throw const AuthException('Please enter a valid email address.');
  }

  /// Rejects addresses whose domain cannot receive email (e.g. a typo
  /// like "gmial.com"). Skipped when there is no internet to check with.
  static Future<void> _checkDomain(String email) async {
    final at = email.lastIndexOf('@');
    final local = email.substring(0, at), domain = email.substring(at + 1).toLowerCase();
    final meant = _domainTypos[domain];
    if (meant != null) throw AuthException('Did you mean $local@$meant? Please check your email address.');

    final receives = await _receivesMail(domain);
    if (receives == false) {
      throw AuthException('"$domain" does not accept email. Please check your email address.');
    }
  }

  /// Whether [domain] has mail servers, looked up over DNS. Null if unknown.
  static Future<bool?> _receivesMail(String domain) async {
    try {
      final response = await http
          .get(Uri.https('dns.google', '/resolve', {'name': domain, 'type': 'MX'}))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (json['Status'] == 3) return false; // the domain does not exist
      if (json['Status'] != 0) return null;
      final answers = (json['Answer'] as List?) ?? const [];
      // "0 ." is a domain saying it takes no email at all.
      return answers.any((a) => a is Map && a['type'] == 15 && a['data'] != '0 .');
    } catch (_) {
      return null;
    }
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
