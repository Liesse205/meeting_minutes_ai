import 'package:flutter/foundation.dart';

/// Runtime configuration, supplied with `--dart-define` at build time.
///
/// No secret is ever hard-coded in the repository. Firebase web keys and the
/// Gemini key are configured by the developer (see README ->
/// "Firebase configuration"). The Gemini key lives **only** in Cloud Functions.
class AppConfig {
  const AppConfig._();

  // ---------------------------------------------------------------- Firebase
  // These values are public identifiers, not secrets, but they are still
  // supplied at build time so that no real project ends up in the repository.
  static const String firebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
  );
  static const String firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String firebaseMessagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
  );
  static const String firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
  );
  static const String firebaseStorageBucket = String.fromEnvironment(
    'FIREBASE_STORAGE_BUCKET',
  );
  static const String functionsRegion = String.fromEnvironment(
    'FUNCTIONS_REGION',
    defaultValue: 'us-central1',
  );

  /// `auto` (default) uses Firebase when configured, otherwise the local
  /// sandbox. `firebase` forces Firebase, `local` forces the sandbox.
  static const String backendMode = String.fromEnvironment(
    'BACKEND_MODE',
    defaultValue: 'auto',
  );

  static bool get hasFirebaseCredentials =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseProjectId.isNotEmpty &&
      firebaseMessagingSenderId.isNotEmpty;

  /// True when the app must run against the in-memory sandbox instead of
  /// Firebase (no credentials, or explicitly requested).
  static bool get forceLocalBackend => backendMode == 'local';

  static const String appName = 'Meeting Minutes AI';
  static const String appVersion = '1.0.0';
  static const String privacyContact = 'privacy@meetingminutes.ai';

  /// Hard limits that keep AI requests (and therefore cost) predictable.
  static const int maxTranscriptCharactersForAnalysis = 24000;
  static const int maxRecordingMinutes = 120;

  static void logConfiguration() {
    if (!kDebugMode) return;
    debugPrint(
      '[AppConfig] mode=$backendMode firebaseConfigured=$hasFirebaseCredentials '
      'project=${firebaseProjectId.isEmpty ? '<none>' : firebaseProjectId}',
    );
  }
}
