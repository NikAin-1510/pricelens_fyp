import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../models/app_user.dart';
import '../models/auth_exception.dart';

/// Where accounts live: [FirebaseAuthSource].
abstract class AuthSource {
  /// The signed-in account, or null for a guest.
  AppUser? get currentUser;

  /// Emits whenever someone signs in, signs out or changes their name.
  Stream<AppUser?> get changes;

  Future<AppUser> register({required String name, required String email, required String password});

  Future<AppUser> login({required String email, required String password});

  Future<AppUser> loginWithGoogle();

  Future<void> sendPasswordReset(String email);

  /// Changes the signed-in user's password after checking [current].
  Future<void> changePassword({required String current, required String next});

  Future<void> logout();
}

/// Firebase Authentication. The session is kept on the device, so the last
/// account stays signed in until the user logs out.
class FirebaseAuthSource implements AuthSource {
  final FirebaseAuth _auth;
  Future<void>? _googleReady;

  FirebaseAuthSource({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  @override
  AppUser? get currentUser => _toUser(_auth.currentUser);

  @override
  Stream<AppUser?> get changes => _auth.userChanges().map(_toUser);

  @override
  Future<AppUser> register({required String name, required String email, required String password}) {
    return _guard(() async {
      final result = await _auth.createUserWithEmailAndPassword(email: email, password: password);
      await result.user!.updateDisplayName(name);
      // A link only a real inbox can receive, confirming the address exists.
      await result.user!.sendEmailVerification().catchError((_) {});
      await result.user!.reload();
      return _auth.currentUser!;
    });
  }

  @override
  Future<AppUser> login({required String email, required String password}) {
    return _guard(() async => (await _auth.signInWithEmailAndPassword(email: email, password: password)).user!);
  }

  @override
  Future<AppUser> loginWithGoogle() {
    return _guard(() async {
      if (kIsWeb) {
        final provider = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
        return (await _auth.signInWithPopup(provider)).user!;
      }
      final google = GoogleSignIn.instance;
      await (_googleReady ??= google.initialize());
      final account = await google.authenticate();
      final credential = GoogleAuthProvider.credential(idToken: account.authentication.idToken);
      return (await _auth.signInWithCredential(credential)).user!;
    });
  }

  @override
  Future<void> sendPasswordReset(String email) => _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> changePassword({required String current, required String next}) => _guard(() async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) throw const AuthException('Please log in again first.');
    try {
      // Firebase only changes a password right after the user proves it is them.
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: email, password: current));
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw const AuthException('Your current password is incorrect.');
      }
      rethrow;
    }
    await user.updatePassword(next);
    return null;
  });

  @override
  Future<void> logout() async {
    if (!kIsWeb && _googleReady != null) {
      // Forget the Google account too, so the next login asks which one to use.
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  static AppUser? _toUser(User? user) {
    if (user == null) return null;
    final email = user.email ?? '';
    final name = user.displayName?.trim() ?? '';
    return AppUser(
      uid: user.uid,
      name: name.isNotEmpty ? name : email.split('@').first,
      email: email,
      hasPassword: user.providerData.any((p) => p.providerId == EmailAuthProvider.PROVIDER_ID),
    );
  }

  /// Runs [action] and turns Firebase and Google errors into readable messages.
  static Future<T> _guard<T>(Future<Object?> Function() action) async {
    try {
      final result = await action();
      return (result is User ? _toUser(result) : result) as T;
    } on FirebaseAuthException catch (e) {
      throw AuthException(_message(e.code));
    } on GoogleSignInException catch (e) {
      throw AuthException(switch (e.code) {
        GoogleSignInExceptionCode.canceled => 'Google sign-in was cancelled.',
        GoogleSignInExceptionCode.clientConfigurationError || GoogleSignInExceptionCode.providerConfigurationError =>
          'Google sign-in is not available on this device yet. Use email and password for now.',
        _ => 'Google sign-in failed. Check your connection and try again.',
      });
    }
  }

  static String _message(String code) => switch (code) {
    'email-already-in-use' => 'An account with this email already exists. Log in instead.',
    'invalid-email' => 'Please enter a valid email address.',
    'weak-password' => 'Password is too weak. Use at least 6 characters.',
    'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Wrong email or password.',
    'user-disabled' => 'This account has been disabled.',
    'too-many-requests' => 'Too many attempts. Wait a moment and try again.',
    'network-request-failed' => 'No internet connection. Connect and try again.',
    'popup-closed-by-user' || 'cancelled-popup-request' => 'Google sign-in was cancelled.',
    'popup-blocked' => 'The browser blocked the Google window. Allow pop-ups and try again.',
    'account-exists-with-different-credential' =>
      'This email already has an account. Log in with your password instead.',
    'operation-not-allowed' => 'This sign-in method is not turned on yet.',
    _ => 'Something went wrong ($code). Please try again.',
  };
}
