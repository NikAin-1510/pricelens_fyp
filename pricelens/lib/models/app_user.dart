/// A signed-in account. Guests have no [AppUser].
class AppUser {
  final String uid;
  final String name;
  final String email;

  /// True when the account signs in with Google instead of a password.
  final bool viaGoogle;

  const AppUser({required this.uid, required this.name, required this.email, this.viaGoogle = false});

  String get initial => name.isEmpty ? '?' : name[0].toUpperCase();
}
