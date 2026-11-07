import 'package:firebase_auth/firebase_auth.dart';

import '../../core/errors/app_exception.dart';
import '../../models/app_user.dart';

/// Authentication contract. The Firebase implementation is used in production;
/// the local implementation keeps the app usable before credentials exist.
abstract class AuthService {
  /// True when authentication is handled by the on-device sandbox.
  bool get isSandbox;

  AppUser? get currentUser;

  Stream<AppUser?> authStateChanges();

  Future<AppUser> signIn({required String email, required String password});

  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  });

  Future<void> signOut();

  Future<void> sendPasswordReset(String email);

  Future<void> updateDisplayName(String name);
}

/// Translates Firebase error codes (and anything else) into a message a user can
/// act on. Kept as a pure function so it can be unit-tested.
String mapAuthError(Object error) {
  if (error is AppException) return error.message;
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Incorrect email or password. Please try again.';
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled. Contact your administrator.';
      case 'email-already-in-use':
        return 'An account already exists for that email address. Try signing in instead.';
      case 'weak-password':
        return 'That password is too weak. Use at least 8 characters with a number.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a minute and try again.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      case 'operation-not-allowed':
        return 'Email & password sign-in is not enabled in this Firebase project.';
      case 'requires-recent-login':
        return 'Please sign in again to complete this action.';
      case 'missing-password':
        return 'Please enter your password.';
      default:
        return error.message ?? 'Authentication failed. Please try again.';
    }
  }
  if (error is FirebaseException) {
    if (error.code == 'unavailable') {
      return 'Cannot reach Firebase. Check your internet connection.';
    }
    if (error.code == 'permission-denied') {
      return 'You do not have permission to perform this action.';
    }
    return error.message ?? 'Something went wrong. Please try again.';
  }
  final String text = error.toString();
  if (text.contains('network')) {
    return 'Network error. Check your connection and try again.';
  }
  return 'Something went wrong. Please try again.';
}
