// ignore_for_file: public_member_api_docs, sort_constructors_first

abstract class AuthException {
  static const codeAuthExceptionNoSessionTokenFound = -1;

  final String message;
  const AuthException({
    required this.message,
  });
}

class NoSessionTokenFoundException extends AuthException {
  NoSessionTokenFoundException() : super(message: 'no session token found');
}

class SessionTokenExpiredException extends AuthException {
  SessionTokenExpiredException()
      : super(message: 'token expired! logging out!');
}

class LoggedOutException implements Exception {
  const LoggedOutException();

  @override
  String toString() =>
      'LoggedOutException: the login this work belonged to has ended';
}
