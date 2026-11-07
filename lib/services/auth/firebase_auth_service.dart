import 'package:firebase_auth/firebase_auth.dart';

import '../../core/errors/app_exception.dart';
import '../../models/app_user.dart';
import 'auth_service.dart';

/// Firebase Authentication implementation.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  bool get isSandbox => false;

  @override
  AppUser? get currentUser {
    final User? user = _auth.currentUser;
    return user == null ? null : _toAppUser(user);
  }

  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().map(
      (User? user) => user == null ? null : _toAppUser(user),
    );
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final UserCredential credential = await _auth.signInWithEmailAndPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
    final User? user = credential.user;
    if (user == null) {
      throw const AppException(
        'Sign-in failed. Please try again.',
        code: 'no-user',
      );
    }
    return _toAppUser(user);
  }

  @override
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final UserCredential credential = await _auth
        .createUserWithEmailAndPassword(
          email: email.trim().toLowerCase(),
          password: password,
        );
    final User? user = credential.user;
    if (user == null) {
      throw const AppException(
        'Could not create your account. Please try again.',
        code: 'no-user',
      );
    }
    final String trimmed = name.trim();
    await user.updateDisplayName(trimmed);
    await user.reload();
    return _toAppUser(_auth.currentUser ?? user, overrideName: trimmed);
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
  }

  @override
  Future<void> updateDisplayName(String name) async {
    final User? user = _auth.currentUser;
    if (user == null) throw const AppException('You are not signed in.');
    await user.updateDisplayName(name.trim());
  }

  AppUser _toAppUser(User user, {String? overrideName}) {
    return AppUser(
      uid: user.uid,
      name: overrideName ?? user.displayName ?? '',
      email: user.email ?? '',
      // Firebase exposes the account creation time in its metadata.
      createdAt: user.metadata.creationTime ?? DateTime.now(),
      photoUrl: user.photoURL,
      lastLoginAt: user.metadata.lastSignInTime,
    );
  }
}
