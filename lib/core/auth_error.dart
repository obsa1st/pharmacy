/// Short, plain login error messages. Wrong email and wrong password
/// intentionally show the same message, so the screen never reveals
/// which one was wrong.
String friendlyAuthError(String code) {
  switch (code) {
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
    case 'invalid-email':
    case 'missing-password':
      return 'Invalid email or password. Please check and try again.';
    case 'user-disabled':
      return 'Your account has been disabled by the administrator.';
    case 'too-many-requests':
      return 'Too many failed attempts. Wait a few minutes and try again.';
    case 'network-request-failed':
      return 'No internet connection. Check your connection and try again.';
    default:
      return 'Could not sign in. Please try again.';
  }
}
