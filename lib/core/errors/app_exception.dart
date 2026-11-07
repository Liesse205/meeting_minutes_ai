/// A user-safe error with a message that can be shown in the UI.
class AppException implements Exception {
  const AppException(this.message, {this.code, this.cause});

  final String message;
  final String? code;
  final Object? cause;

  @override
  String toString() => message;
}

/// Thrown when a feature needs Firebase / Gemini / a microphone and one of them
/// is not available. The UI turns this into an actionable explanation instead
/// of a generic failure.
class FeatureUnavailableException extends AppException {
  const FeatureUnavailableException(super.message, {super.code, super.cause});
}

/// Thrown when the signed-in user is not allowed to perform an action.
class PermissionDeniedException extends AppException {
  const PermissionDeniedException(super.message, {super.code, super.cause});
}

/// Thrown when a requested record does not exist (or is not visible to the user).
class NotFoundException extends AppException {
  const NotFoundException(super.message, {super.code, super.cause});
}

/// Maps an unknown error into something presentable.
String describeError(Object error) {
  if (error is AppException) return error.message;
  final String raw = error.toString();
  if (raw.startsWith('Exception: ')) return raw.substring('Exception: '.length);
  return raw;
}
