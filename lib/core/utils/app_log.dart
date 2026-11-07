import 'package:flutter/foundation.dart';

/// Minimal debug logger. Keeps release builds quiet and gives a single place to
/// silence noisy packages while debugging.
abstract final class AppLog {
  static void d(String message, [Object? error]) {
    if (kDebugMode) debugPrint(error == null ? message : '$message ($error)');
  }

  static void e(String message, [Object? error]) {
    if (kDebugMode) {
      debugPrint('ERROR: $message${error == null ? '' : ' -> $error'}');
    }
  }
}
