import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/app_log.dart';
import '../models/app_user.dart';
import '../services/app_services.dart';
import '../services/auth/auth_service.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// Owns the authentication session. Profile data lives in ProfileProvider.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._services);

  final AppServices _services;
  StreamSubscription<AppUser?>? _subscription;

  AuthStatus _status = AuthStatus.unknown;
  AppUser? _user;
  bool _busy = false;
  String? _error;

  AuthStatus get status => _status;
  AppUser? get user => _user;
  bool get busy => _busy;
  String? get error => _error;
  bool get isSignedIn => _status == AuthStatus.authenticated && _user != null;
  bool get isSandbox => _services.auth.isSandbox;

  Future<void> initialize() async {
    _subscription ??= _services.auth.authStateChanges().listen(
      (AppUser? user) => _handleAuthChange(user),
      onError: (Object error) {
        AppLog.e('Auth stream error', error);
        _error = mapAuthError(error);
        _status = AuthStatus.unauthenticated;
        notifyListeners();
      },
    );
    // The Firebase stream emits immediately; the sandbox emits its restored
    // session on first listen as well.
    final AppUser? current = _services.auth.currentUser;
    if (current != null && _status == AuthStatus.unknown) {
      await _handleAuthChange(current);
    }
  }

  Future<void> _handleAuthChange(AppUser? user) async {
    if (user == null) {
      _user = null;
      _status = AuthStatus.unauthenticated;
      notifyListeners();
      return;
    }
    _status = AuthStatus.authenticated;
    // Make sure a profile document exists (first sign-in / restored session).
    try {
      final AppUser profile = await _services.users.ensureProfile(user);
      _user = profile;
    } catch (error) {
      AppLog.e('Could not ensure profile', error);
      _user = user;
    }
    notifyListeners();
  }

  Future<bool> signIn({required String email, required String password}) async {
    _setBusy(true);
    try {
      final AppUser user = await _services.auth.signIn(
        email: email,
        password: password,
      );
      await _handleAuthChange(user);
      return true;
    } catch (error) {
      _error = mapAuthError(error);
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
  }) async {
    _setBusy(true);
    try {
      final AppUser user = await _services.auth.register(
        name: name,
        email: email,
        password: password,
      );
      await _handleAuthChange(user);
      return true;
    } catch (error) {
      _error = mapAuthError(error);
      return false;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> signOut() async {
    _setBusy(true);
    try {
      await _services.auth.signOut();
      _user = null;
      _status = AuthStatus.unauthenticated;
    } catch (error) {
      _error = mapAuthError(error);
    } finally {
      _setBusy(false);
    }
  }

  /// Returns `null` on success, or a user-facing message on failure.
  Future<String?> sendPasswordReset(String email) async {
    try {
      await _services.auth.sendPasswordReset(email);
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<bool> updateDisplayName(String name) async {
    try {
      await _services.auth.updateDisplayName(name);
      if (_user != null) {
        _user = _user!.copyWith(name: name.trim());
      }
      notifyListeners();
      return true;
    } catch (error) {
      _error = mapAuthError(error);
      notifyListeners();
      return false;
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  void _setBusy(bool value) {
    _busy = value;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
