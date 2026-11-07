import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/app_log.dart';
import '../models/app_user.dart';
import '../models/group.dart';
import '../models/group_member.dart';
import '../services/app_services.dart';

/// Live list of the user's groups plus group/member management.
class GroupProvider extends ChangeNotifier {
  GroupProvider(this._services);

  final AppServices _services;
  StreamSubscription<List<Group>>? _subscription;
  String? _uid;

  List<Group> _groups = const <Group>[];
  bool _loading = true;
  String? _error;

  List<Group> get groups => _groups;
  bool get loading => _loading;
  String? get error => _error;
  String? get uid => _uid;

  void syncUser(AppUser? user) {
    if (user == null) {
      _subscription?.cancel();
      _subscription = null;
      _uid = null;
      _groups = const <Group>[];
      _loading = false;
      _error = null;
      notifyListeners();
      return;
    }
    if (_uid == user.uid) return;
    _uid = user.uid;
    _loading = true;
    _error = null;
    _subscription?.cancel();
    _subscription = _services.groups
        .watchMyGroups(user.uid)
        .listen(
          (List<Group> groups) {
            _groups = groups;
            _loading = false;
            _error = null;
            notifyListeners();
          },
          onError: (Object error) {
            AppLog.e('Groups stream failed', error);
            _loading = false;
            _error = describeError(error);
            notifyListeners();
          },
        );
    notifyListeners();
  }

  /// Resubscribes after an error. The UI's "Retry" action calls this.
  void reload() {
    final String? uid = _uid;
    if (uid == null) return;
    _loading = true;
    _error = null;
    notifyListeners();
    _subscription?.cancel();
    _subscription = _services.groups
        .watchMyGroups(uid)
        .listen(
          (List<Group> groups) {
            _groups = groups;
            _loading = false;
            _error = null;
            notifyListeners();
          },
          onError: (Object error) {
            _loading = false;
            _error = describeError(error);
            notifyListeners();
          },
        );
  }

  Group? byId(String id) {
    for (final Group group in _groups) {
      if (group.id == id) return group;
    }
    return null;
  }

  GroupRole? roleIn(String groupId) {
    final Group? group = byId(groupId);
    if (group == null || _uid == null) return null;
    return group.contains(_uid!) ? group.roleOf(_uid!) : null;
  }

  Stream<List<GroupMember>> watchMembers(String groupId) =>
      _services.groups.watchMembers(groupId);

  Future<List<GroupMember>> membersOf(String groupId) async {
    try {
      return await _services.groups.watchMembers(groupId).first;
    } catch (error) {
      AppLog.e('Could not load members', error);
      return const <GroupMember>[];
    }
  }

  Future<GroupMember?> myMembership(String groupId) async {
    final String? uid = _uid;
    if (uid == null) return null;
    final List<GroupMember> members = await membersOf(groupId);
    for (final GroupMember member in members) {
      if (member.userId == uid) return member;
    }
    return null;
  }

  Future<Group?> createGroup({
    required String name,
    required String description,
    required AppUser owner,
  }) async {
    try {
      _error = null;
      return await _services.groups.createGroup(
        name: name,
        description: description,
        owner: owner,
      );
    } catch (error) {
      _error = describeError(error);
      notifyListeners();
      return null;
    }
  }

  /// Returns an error message, or `null` on success.
  Future<String?> joinGroup(String code) async {
    final String? uid = _uid;
    if (uid == null) return 'You are not signed in.';
    try {
      final AppUser? profile = await _services.users.getProfile(uid);
      if (profile == null) return 'Your profile could not be loaded.';
      await _services.groups.joinWithCode(code: code, user: profile);
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> addMemberByEmail({
    required Group group,
    required String email,
  }) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.groups.addMemberByEmail(
        group: group,
        email: email,
        actor: actor,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> removeMember({
    required Group group,
    required String memberId,
  }) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.groups.removeMember(
        group: group,
        memberId: memberId,
        actor: actor,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> changeRole({
    required Group group,
    required String memberId,
    required GroupRole role,
  }) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.groups.changeRole(
        group: group,
        memberId: memberId,
        role: role,
        actor: actor,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> deleteGroup(Group group) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.groups.deleteGroup(group: group, actor: actor);
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> updateGroup({
    required Group group,
    String? name,
    String? description,
  }) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.groups.updateGroup(
        group: group,
        actor: actor,
        name: name,
        description: description,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<AppUser?> _currentUser() async {
    final String? uid = _uid;
    if (uid == null) return null;
    return _services.users.getProfile(uid);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
