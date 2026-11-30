import 'failures.dart';

/// Maps raw exceptions / API strings into safe UI copy.
/// Never surfaces backend stack traces, status payloads, or technical details.
class UserFacingError {
  UserFacingError._();

  static const String networkTitle = 'Network error';
  static const String networkMessage =
      'Unable to connect. Please check your internet connection and try again.';

  static const String genericTitle = 'Something went wrong';
  static const String genericMessage =
      'We couldn\'t complete this request. Please try again.';

  static bool isNetwork(Object? error) {
    if (error == null) return false;
    if (error is NetworkFailure) return true;
    final typeName = error.runtimeType.toString().toLowerCase();
    if (typeName.contains('networkfailure') ||
        typeName.contains('networkexception')) {
      return true;
    }
    final raw = _raw(error).toLowerCase();
    return raw.contains('socketexception') ||
        raw.contains('networkexception') ||
        raw.contains('networkfailure') ||
        raw.contains('network failure') ||
        raw.contains('network error') ||
        raw.contains('no internet') ||
        raw.contains('failed to fetch') ||
        raw.contains('connection timeout') ||
        raw.contains('connection timed out') ||
        raw.contains('failed host lookup') ||
        raw.contains('network is unreachable') ||
        raw.contains('connection refused') ||
        raw.contains('connection reset') ||
        raw.contains('clientexception') ||
        raw.contains('xmlhttprequest') ||
        raw.contains('handshake exception') ||
        raw.contains('cors') ||
        (raw.contains('timeout') && raw.contains('connection'));
  }

  static const String rateLimitTitle = 'Too many login attempts';
  static const String rateLimitMessage =
      'You have tried to log in too many times. Please try again after an hour.';

  /// HTTP 429 from the API. The only limit left is repeated logins (15 per hour).
  static bool isRateLimit(Object? error) {
    if (error == null) return false;
    final raw = _raw(error).toLowerCase();
    return raw.contains('too many requests') ||
        raw.contains('too many otp') ||
        raw.contains('too many login') ||
        raw.contains('statuscode: 429') ||
        raw.contains('status code 429') ||
        RegExp(r'\b429\b').hasMatch(raw);
  }

  static String titleFor(Object? error) {
    if (isNetwork(error)) return networkTitle;
    if (isRateLimit(error)) return rateLimitTitle;
    return genericTitle;
  }

  static String messageFor(Object? error) {
    if (isNetwork(error)) return networkMessage;
    if (isRateLimit(error)) return rateLimitMessage;
    return genericMessage;
  }

  /// Prefer this for dialogs / snackbars / inline banners.
  static String sanitize(Object? error) => messageFor(error);

  static String _raw(Object error) {
    if (error is String) return error;
    if (error is Failure) {
      return '${error.runtimeType} ${error.message}';
    }
    return error.toString();
  }
}
