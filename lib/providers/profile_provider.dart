import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../models/app_user.dart';
import '../services/app_services.dart';

/// Owns the signed-in user's profile document and notification preferences.
class ProfileProvider extends ChangeNotifier {
  ProfileProvider(this._services);

  final AppServices _services;
  StreamSubscription<AppUser?>? _subscription;
  String? _uid;

  AppUser? _profile;
  bool _loading = true;
  String? _error;
  bool _saving = false;

  AppUser? get profile => _profile;
  bool get loading => _loading;
  String? get error => _error;
  bool get saving => _saving;
  bool get notificationsEnabled => _profile?.notificationsEnabled ?? true;

  /// Called by the proxy provider whenever authentication changes.
  void syncUser(AppUser? user) {
    if (user == null) {
      _uid = null;
      _profile = null;
      _loading = false;
      _subscription?.cancel();
      _subscription = null;
      notifyListeners();
      return;
    }
    if (_uid == user.uid) {
      _profile = _profile ?? user;
      return;
    }
    _uid = user.uid;
    _loading = true;
    _error = null;
    _profile = user;
    _subscription?.cancel();
    _subscription = _services.users
        .watchProfile(user.uid)
        .listen(
          (AppUser? profile) {
            _profile = profile ?? _profile;
            _loading = false;
            _error = null;
            notifyListeners();
            if (!_services.isSandbox) {
              _services.notifications.registerPushToken(
                uid: user.uid,
                users: _services.users,
              );
            }
          },
          onError: (Object error) {
            _loading = false;
            _error = describeError(error);
            notifyListeners();
          },
        );
    notifyListeners();
  }

  Future<bool> updateName(String name) => _update(name: name, syncAuth: true);

  Future<bool> updateJobTitle(String jobTitle) => _update(jobTitle: jobTitle);

  Future<bool> setNotificationsEnabled(bool enabled) async {
    final bool ok = await _update(notificationsEnabled: enabled);
    if (ok && enabled) {
      await _services.notifications.requestPermission();
    }
    return ok;
  }

  Future<bool> _update({
    String? name,
    String? jobTitle,
    bool? notificationsEnabled,
    bool syncAuth = false,
  }) async {
    final AppUser? current = _profile;
    if (current == null) return false;
    _saving = true;
    _error = null;
    notifyListeners();
    try {
      await _services.users.updateProfile(
        current.uid,
        name: name,
        jobTitle: jobTitle,
        notificationsEnabled: notificationsEnabled,
      );
      if (syncAuth && name != null) {
        await _services.auth.updateDisplayName(name);
      }
      _profile = _profile?.copyWith(
        name: name,
        jobTitle: jobTitle,
        notificationsEnabled: notificationsEnabled,
      );
      return true;
    } catch (error) {
      _error = describeError(error);
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    final String? uid = _uid;
    if (uid == null) return;
    _loading = true;
    notifyListeners();
    _profile = await _services.users.getProfile(uid) ?? _profile;
    _loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
