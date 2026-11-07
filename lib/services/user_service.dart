import '../core/utils/app_log.dart';
import '../models/app_user.dart';
import 'data/app_data_store.dart';
import 'data/store_query.dart';

/// Reads and writes user profile documents (`users/{uid}`).
class UserService {
  UserService(this._store);

  final AppDataStore _store;

  Stream<AppUser?> watchProfile(String uid) {
    return _store
        .watchDocument('users/$uid')
        .map(
          (Map<String, dynamic>? data) =>
              data == null ? null : AppUser.fromMap(uid, data),
        );
  }

  Future<AppUser?> getProfile(String uid) async {
    final Map<String, dynamic>? data = await _store.getDocument('users/$uid');
    return data == null ? null : AppUser.fromMap(uid, data);
  }

  /// Creates the profile document on first sign-in and refreshes the fields that
  /// Firebase Auth owns (display name / email).
  Future<AppUser> ensureProfile(AppUser seed) async {
    final Map<String, dynamic>? existing = await _store.getDocument(
      'users/${seed.uid}',
    );
    if (existing == null) {
      final AppUser profile = AppUser(
        uid: seed.uid,
        name: seed.name.trim().isEmpty
            ? _nameFromEmail(seed.email)
            : seed.name.trim(),
        email: seed.email,
        createdAt: seed.createdAt,
        lastLoginAt: DateTime.now(),
      );
      await _store.setDocument('users/${seed.uid}', profile.toMap());
      return profile;
    }

    final AppUser profile = AppUser.fromMap(seed.uid, existing);
    final AppUser refreshed = profile.copyWith(
      name: seed.name.trim().isEmpty ? profile.name : seed.name.trim(),
      lastLoginAt: DateTime.now(),
    );
    if (refreshed.name != profile.name || profile.email.isEmpty) {
      await _store.setDocument(
        'users/${seed.uid}',
        refreshed.toMap(),
        merge: true,
      );
    }
    return refreshed;
  }

  Future<void> updateProfile(
    String uid, {
    String? name,
    String? jobTitle,
    bool? notificationsEnabled,
    String? photoUrl,
    bool clearJobTitle = false,
  }) async {
    final Map<String, dynamic> data = <String, dynamic>{};
    if (name != null) data['name'] = name.trim();
    if (jobTitle != null) data['jobTitle'] = jobTitle.trim();
    if (clearJobTitle) data['jobTitle'] = null;
    if (notificationsEnabled != null) {
      data['notificationsEnabled'] = notificationsEnabled;
    }
    if (photoUrl != null) data['photoUrl'] = photoUrl;
    if (data.isEmpty) return;
    await _store.updateDocument('users/$uid', data);
  }

  /// Stores the FCM token used by the weekly reminder Cloud Function.
  ///
  /// It lives in `pushTokens/{uid}` rather than on the profile so that the
  /// workspace directory (readable by signed-in members) never exposes it.
  Future<void> savePushToken(String uid, String token) async {
    await _store.setDocument('pushTokens/$uid', <String, dynamic>{
      'token': token,
      'updatedAt': DateTime.now(),
    }, merge: true);
  }

  /// Finds a registered user by email. Used by "add member by email".
  Future<AppUser?> findByEmail(String email) async {
    final String normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    try {
      final List<StoreDocument> results = await _store.getQuery(
        const StoreQuery('users')
            .where('email', StoreFilterOp.isEqualTo, normalized),
      );
      if (results.isEmpty) return null;
      return AppUser.fromMap(results.first.id, results.first.data);
    } catch (error) {
      AppLog.e('findByEmail failed', error);
      return null;
    }
  }

  static String _nameFromEmail(String email) {
    final String local = email
        .split('@')
        .first
        .replaceAll(RegExp(r'[._-]+'), ' ')
        .trim();
    if (local.isEmpty) return 'Member';
    return local
        .split(' ')
        .map(
          (String word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }
}
