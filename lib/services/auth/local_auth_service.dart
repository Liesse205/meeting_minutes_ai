import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../models/app_user.dart';
import '../data/memory_data_store.dart';
import '../data/store_query.dart';
import 'auth_service.dart';

/// On-device authentication for the local sandbox (no Firebase credentials).
///
/// Accounts live in the same sandbox store as the rest of the data, passwords
/// are stored salted + hashed (never in clear text), and the session survives
/// restarts through [SharedPreferences]. This is a development convenience —
/// it is never used when Firebase is configured.
class LocalAuthService implements AuthService {
  LocalAuthService({required this._store});

  static const String _accountCollection = 'sandboxAccounts';
  static const String _sessionKey = 'mmai.sandbox.session';
  static const String _salt = 'meeting-minutes-ai::sandbox';

  final MemoryDataStore _store;
  final StreamController<AppUser?> _controller =
      StreamController<AppUser?>.broadcast();
  final Uuid _uuid = const Uuid();
  AppUser? _currentUser;

  @override
  bool get isSandbox => true;

  @override
  AppUser? get currentUser => _currentUser;

  /// Restores a previous sandbox session. Call before running the app.
  Future<void> initialize() async {
    await _store.load();
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? uid = prefs.getString(_sessionKey);
    if (uid == null) return;
    final Map<String, dynamic>? profile = await _store.getDocument(
      'users/$uid',
    );
    if (profile == null) return;
    _currentUser = AppUser.fromMap(uid, profile);
    _controller.add(_currentUser);
  }

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _currentUser;
    yield* _controller.stream;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    await _store.load();
    final String normalized = email.trim().toLowerCase();
    final List<StoreDocument> matches = await _store.getQuery(
      StoreQuery(_accountCollection)
          .where('email', StoreFilterOp.isEqualTo, normalized),
    );
    if (matches.isEmpty) {
      throw const AppException(
        'Incorrect email or password. Please try again.',
        code: 'user-not-found',
      );
    }
    final StoreDocument account = matches.first;
    if (account.data['passwordHash'] !=
        _hash(password, account.data['salt'] as String? ?? _salt)) {
      throw const AppException(
        'Incorrect email or password. Please try again.',
        code: 'wrong-password',
      );
    }

    final String uid = account.id;
    final Map<String, dynamic>? profileData = await _store.getDocument(
      'users/$uid',
    );
    final AppUser profile = profileData != null
        ? AppUser.fromMap(uid, profileData)
        : AppUser(
            uid: uid,
            name: account.data['name'] as String? ?? '',
            email: normalized,
            createdAt: DateTime.now(),
          );
    await _store.setDocument(
      'users/$uid',
      profile.copyWith(lastLoginAt: DateTime.now()).toMap(),
      merge: true,
    );
    await _setSession(uid);
    _currentUser = profile;
    _controller.add(_currentUser);
    return profile;
  }

  @override
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await _store.load();
    final String normalized = email.trim().toLowerCase();
    final List<StoreDocument> existing = await _store.getQuery(
      StoreQuery(_accountCollection)
          .where('email', StoreFilterOp.isEqualTo, normalized),
    );
    if (existing.isNotEmpty) {
      throw const AppException(
        'An account already exists for that email address. Try signing in instead.',
        code: 'email-already-in-use',
      );
    }

    final String uid = _uuid.v4();
    final String salt = _uuid.v4();
    final DateTime now = DateTime.now();
    await _store.setDocument('$_accountCollection/$uid', <String, dynamic>{
      'uid': uid,
      'email': normalized,
      'name': name.trim(),
      'passwordHash': _hash(password, salt),
      'salt': salt,
      'createdAt': now,
    });

    final AppUser profile = AppUser(
      uid: uid,
      name: name.trim(),
      email: normalized,
      createdAt: now,
      lastLoginAt: now,
    );
    await _store.setDocument('users/$uid', profile.toMap());
    await _setSession(uid);
    _currentUser = profile;
    _controller.add(_currentUser);
    return profile;
  }

  @override
  Future<void> signOut() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    _currentUser = null;
    _controller.add(null);
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    await _store.load();
    final String normalized = email.trim().toLowerCase();
    final List<StoreDocument> existing = await _store.getQuery(
      StoreQuery(_accountCollection)
          .where('email', StoreFilterOp.isEqualTo, normalized),
    );
    if (existing.isEmpty) {
      // Same message as success: never reveal which emails are registered.
      return;
    }
    throw const FeatureUnavailableException(
      'Password reset emails are only sent by Firebase. In sandbox mode, '
      'reset the sandbox data from Settings and create a new account.',
      code: 'sandbox-reset',
    );
  }

  @override
  Future<void> updateDisplayName(String name) async {
    final AppUser? user = _currentUser;
    if (user == null) throw const AppException('You are not signed in.');
    final AppUser updated = user.copyWith(name: name.trim());
    await _store.setDocument('users/${user.uid}', updated.toMap(), merge: true);
    await _store.updateDocument(
      '$_accountCollection/${user.uid}',
      <String, dynamic>{'name': name.trim()},
    );
    _currentUser = updated;
    _controller.add(updated);
  }

  Future<void> _setSession(String uid) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, uid);
  }

  /// Salted hash used by the sandbox (also used to seed the demo account).
  static String hashPassword(String password, String salt) =>
      sha256.convert(utf8.encode('$salt::$password::$_salt')).toString();

  String _hash(String password, String salt) => hashPassword(password, salt);

  void dispose() => _controller.close();
}
