/// A signed-in account. Guests have no [AppUser].
class AppUser {
  final String uid;
  final String name;
  final String email;

  /// True when the account has a PriceLens password, even if Google is linked too.
  final bool hasPassword;

  const AppUser({required this.uid, required this.name, required this.email, this.hasPassword = false});

  String get initial => name.isEmpty ? '?' : name[0].toUpperCase();
}
