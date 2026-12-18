/// A sign-in problem with a message that can be shown to the user.
class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}
