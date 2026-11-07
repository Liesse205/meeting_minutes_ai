import 'dart:math';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:uuid/uuid.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/app_log.dart';
import '../models/app_user.dart';
import '../models/group.dart';
import '../models/group_member.dart';
import 'data/app_data_store.dart';
import 'data/collections.dart';
import 'data/store_query.dart';
import 'user_service.dart';

/// Creates groups, manages members and enforces role-based permissions.
///
/// Every write that changes membership also refreshes the denormalised
/// `memberIds` array on the group's meetings/transcripts/decisions/action items.
/// That array is what both the queries and the Firestore rules use.
class GroupService {
  GroupService(this._store, this._users, {this._functions});

  final AppDataStore _store;
  final UserService _users;

  /// Present in Firebase mode. Joining a group with an invite code needs a
  /// server call because a non-member is not allowed to read the group or fan
  /// the new member out to existing meetings and tasks.
  final FirebaseFunctions? _functions;
  final Uuid _uuid = const Uuid();
  final Random _random = Random.secure();

  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const int _fanOutChunkSize = 400;

  // ------------------------------------------------------------------- reads

  /// Live list of the groups the signed-in user belongs to.
  Stream<List<Group>> watchMyGroups(String uid) {
    return _store
        .watchQuery(
          const StoreQuery(Db.groups)
              .where('memberIds', StoreFilterOp.arrayContains, uid),
        )
        .map((List<StoreDocument> docs) {
          final List<Group> groups =
              docs
                  .map((StoreDocument d) => Group.fromMap(d.id, d.data))
                  .toList()
                ..sort(
                  (Group a, Group b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );
          return groups;
        });
  }

  Stream<Group?> watchGroup(String groupId) {
    return _store
        .watchDocument(Db.group(groupId))
        .map(
          (Map<String, dynamic>? data) =>
              data == null ? null : Group.fromMap(groupId, data),
        );
  }

  Future<Group?> getGroup(String groupId) async {
    final Map<String, dynamic>? data = await _store.getDocument(
      Db.group(groupId),
    );
    return data == null ? null : Group.fromMap(groupId, data);
  }

  Stream<List<GroupMember>> watchMembers(String groupId) {
    return _store.watchQuery(StoreQuery(Db.groupMembers(groupId))).map((
      List<StoreDocument> docs,
    ) {
      final List<GroupMember> members =
          docs
              .map(
                (StoreDocument d) => GroupMember.fromMap(d.id, groupId, d.data),
              )
              .toList()
            ..sort((GroupMember a, GroupMember b) {
              final int byRole = a.role.index.compareTo(b.role.index);
              return byRole != 0
                  ? byRole
                  : a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });
      return members;
    });
  }

  /// Returns the caller's role, or `null` when they are not a member.
  Future<GroupRole?> roleOf(String groupId, String uid) async {
    final Group? group = await getGroup(groupId);
    if (group == null || !group.contains(uid)) return null;
    return group.roleOf(uid);
  }

  /// Throws unless [uid] is a member of [groupId].
  Future<GroupRole> requireMembership(String groupId, String uid) async {
    final GroupRole? role = await roleOf(groupId, uid);
    if (role == null) {
      throw const PermissionDeniedException(
        'You are not a member of this group.',
      );
    }
    return role;
  }

  // ------------------------------------------------------------------ writes

  Future<Group> createGroup({
    required String name,
    required String description,
    required AppUser owner,
  }) async {
    final String groupId = _uuid.v4();
    final String inviteCode = await _generateInviteCode();
    final DateTime now = DateTime.now();
    final Group group = Group(
      id: groupId,
      name: name.trim(),
      description: description.trim(),
      ownerId: owner.uid,
      ownerName: owner.displayName,
      memberIds: <String>[owner.uid],
      inviteCode: inviteCode,
      createdAt: now,
      updatedAt: now,
    );
    final GroupMember membership = GroupMember(
      userId: owner.uid,
      groupId: groupId,
      name: owner.displayName,
      email: owner.email,
      role: GroupRole.owner,
      joinedAt: now,
      photoUrl: owner.photoUrl,
    );
    await _store.writeBatch(<StoreWrite>[
      StoreWrite.set(Db.group(groupId), group.toMap()),
      StoreWrite.set(Db.groupMember(groupId, owner.uid), membership.toMap()),
    ]);
    return group;
  }

  Future<Group> updateGroup({
    required Group group,
    required AppUser actor,
    String? name,
    String? description,
  }) async {
    _requireManager(group, actor);
    await _store.updateDocument(Db.group(group.id), <String, dynamic>{
      'name': (name ?? group.name).trim(),
      'description': (description ?? group.description).trim(),
      'updatedAt': DateTime.now(),
    });
    return group.copyWith(name: name, description: description);
  }

  /// Joins a group with its invite code.
  Future<Group> joinWithCode({
    required String code,
    required AppUser user,
  }) async {
    final String normalized = code.trim().toUpperCase();
    if (normalized.length < 6) {
      throw const AppException('Enter a valid 6-character invite code.');
    }
    final FirebaseFunctions? functions = _functions;
    if (functions != null) {
      return _joinViaCloudFunction(functions, normalized);
    }
    final List<StoreDocument> matches = await _store.getQuery(
      const StoreQuery(Db.groups)
          .where('inviteCode', StoreFilterOp.isEqualTo, normalized),
    );
    if (matches.isEmpty) {
      throw const NotFoundException(
        'No group found for that invite code. Check the code and try again.',
      );
    }
    final Group group = Group.fromMap(matches.first.id, matches.first.data);
    if (group.contains(user.uid)) {
      throw const AppException('You are already a member of this group.');
    }
    final List<String> members = <String>[...group.memberIds, user.uid];
    await _store.writeBatch(<StoreWrite>[
      StoreWrite.update(Db.group(group.id), <String, dynamic>{
        'memberIds': members,
        'updatedAt': DateTime.now(),
      }),
      StoreWrite.set(
        Db.groupMember(group.id, user.uid),
        GroupMember(
          userId: user.uid,
          groupId: group.id,
          name: user.displayName,
          email: user.email,
          role: GroupRole.member,
          joinedAt: DateTime.now(),
          photoUrl: user.photoUrl,
        ).toMap(),
      ),
    ]);
    await _fanOutMembership(group.id, members);
    return group.copyWith(memberIds: members);
  }

  /// Production join path: the Cloud Function performs the membership write and
  /// the memberIds fan-out with admin privileges, then returns the group id.
  Future<Group> _joinViaCloudFunction(
    FirebaseFunctions functions,
    String code,
  ) async {
    try {
      final HttpsCallableResult<dynamic> result = await functions
          .httpsCallable('joinGroupWithCode')
          .call(<String, dynamic>{'code': code});
      final Object? data = result.data;
      final String groupId = data is Map
          ? (data['groupId'] ?? '').toString()
          : '';
      if (groupId.isEmpty) {
        throw const AppException('The group could not be joined. Try again.');
      }
      final Group? group = await getGroup(groupId);
      if (group == null) {
        throw const AppException(
          'You joined the group, but it could not be loaded. Pull to refresh.',
        );
      }
      return group;
    } on FirebaseFunctionsException catch (error) {
      throw AppException(
        error.message ?? 'The group could not be joined.',
        code: error.code,
      );
    }
  }

  /// Adds a registered user by email (admins/owners only).
  Future<Group> addMemberByEmail({
    required Group group,
    required String email,
    required AppUser actor,
  }) async {
    _requireManager(group, actor);
    final AppUser? user = await _users.findByEmail(email);
    if (user == null) {
      throw const NotFoundException(
        'No account uses that email yet. Share the group invite code instead.',
      );
    }
    if (group.contains(user.uid)) {
      throw AppException(
        '${user.displayName} is already a member of this group.',
      );
    }
    final List<String> members = <String>[...group.memberIds, user.uid];
    await _store.writeBatch(<StoreWrite>[
      StoreWrite.update(Db.group(group.id), <String, dynamic>{
        'memberIds': members,
        'updatedAt': DateTime.now(),
      }),
      StoreWrite.set(
        Db.groupMember(group.id, user.uid),
        GroupMember(
          userId: user.uid,
          groupId: group.id,
          name: user.displayName,
          email: user.email,
          role: GroupRole.member,
          joinedAt: DateTime.now(),
          photoUrl: user.photoUrl,
        ).toMap(),
      ),
    ]);
    await _fanOutMembership(group.id, members);
    return group.copyWith(memberIds: members);
  }

  /// Removes a member, or lets the caller leave the group themselves.
  Future<Group> removeMember({
    required Group group,
    required String memberId,
    required AppUser actor,
  }) async {
    final bool isSelf = actor.uid == memberId;
    if (!isSelf) _requireManager(group, actor);
    if (memberId == group.ownerId) {
      throw const PermissionDeniedException(
        'The group owner cannot be removed. Transfer ownership first.',
      );
    }
    final List<String> members = group.memberIds
        .where((String id) => id != memberId)
        .toList();
    final List<String> admins = group.adminIds
        .where((String id) => id != memberId)
        .toList();
    await _store.writeBatch(<StoreWrite>[
      StoreWrite.update(Db.group(group.id), <String, dynamic>{
        'memberIds': members,
        'adminIds': admins,
        'updatedAt': DateTime.now(),
      }),
      StoreWrite.delete(Db.groupMember(group.id, memberId)),
    ]);
    await _fanOutMembership(group.id, members);
    return group.copyWith(memberIds: members, adminIds: admins);
  }

  /// Promotes/demotes a member (owner only).
  Future<Group> changeRole({
    required Group group,
    required String memberId,
    required GroupRole role,
    required AppUser actor,
  }) async {
    if (!group.isOwner(actor.uid)) {
      throw const PermissionDeniedException(
        'Only the group owner can change roles.',
      );
    }
    if (memberId == group.ownerId) {
      throw const AppException('The owner already has full access.');
    }
    if (!group.memberIds.contains(memberId)) {
      throw const NotFoundException(
        'That person is not a member of this group.',
      );
    }

    final List<String> admins = <String>[...group.adminIds];
    if (role == GroupRole.admin) {
      if (!admins.contains(memberId)) admins.add(memberId);
    } else {
      admins.remove(memberId);
    }

    final Map<String, dynamic>? existingMember = await _store.getDocument(
      Db.groupMember(group.id, memberId),
    );
    await _store.writeBatch(<StoreWrite>[
      StoreWrite.update(Db.group(group.id), <String, dynamic>{
        'adminIds': admins,
        'updatedAt': DateTime.now(),
      }),
      StoreWrite.set(Db.groupMember(group.id, memberId), <String, dynamic>{
        ...?existingMember,
        'role': role.name,
        'userId': memberId,
        'groupId': group.id,
      }, merge: true),
    ]);
    return group.copyWith(adminIds: admins);
  }

  Future<void> deleteGroup({
    required Group group,
    required AppUser actor,
  }) async {
    if (!group.isOwner(actor.uid)) {
      throw const PermissionDeniedException(
        'Only the group owner can delete this group.',
      );
    }
    final List<StoreWrite> writes = <StoreWrite>[
      StoreWrite.delete(Db.group(group.id)),
      ...(await _store.getQuery(StoreQuery(Db.groupMembers(group.id)))).map(
        (StoreDocument m) => StoreWrite.delete(Db.groupMember(group.id, m.id)),
      ),
    ];
    for (final String collection in <String>[
      Db.meetings,
      Db.transcripts,
      Db.decisions,
      Db.actionItems,
    ]) {
      final List<StoreDocument> docs = await _store.getQuery(
        StoreQuery(collection)
            .where('groupId', StoreFilterOp.isEqualTo, group.id),
      );
      writes.addAll(
        docs.map((StoreDocument d) => StoreWrite.delete('$collection/${d.id}')),
      );
    }
    await _writeInChunks(writes);
  }

  // ---------------------------------------------------------------- internals

  void _requireManager(Group group, AppUser actor) {
    final GroupRole role = group.roleOf(actor.uid);
    if (!group.contains(actor.uid) || !role.canManageGroup) {
      throw const PermissionDeniedException(
        'Only group admins can manage members of this group.',
      );
    }
  }

  Future<String> _generateInviteCode() async {
    for (int attempt = 0; attempt < 6; attempt++) {
      final String code = List<String>.generate(
        6,
        (_) => _codeAlphabet[_random.nextInt(_codeAlphabet.length)],
      ).join();
      final List<StoreDocument> existing = await _store.getQuery(
        const StoreQuery(Db.groups)
            .where('inviteCode', StoreFilterOp.isEqualTo, code),
      );
      if (existing.isEmpty) return code;
    }
    throw const AppException(
      'Could not create an invite code. Please try again.',
    );
  }

  /// Keeps `memberIds` in sync on the group's documents so that queries and
  /// security rules always reflect the current membership.
  Future<void> _fanOutMembership(String groupId, List<String> memberIds) async {
    final List<StoreWrite> writes = <StoreWrite>[];
    for (final String collection in <String>[
      Db.meetings,
      Db.transcripts,
      Db.decisions,
      Db.actionItems,
    ]) {
      try {
        final List<StoreDocument> docs = await _store.getQuery(
          StoreQuery(collection)
              .where('groupId', StoreFilterOp.isEqualTo, groupId),
        );
        for (final StoreDocument doc in docs) {
          writes.add(
            StoreWrite.update('$collection/${doc.id}', <String, dynamic>{
              'memberIds': memberIds,
            }),
          );
        }
      } catch (error) {
        // A failed fan-out must not block the membership change itself; the
        // security rules still protect the data through the group document.
        AppLog.e('Membership fan-out failed for $collection', error);
      }
    }
    await _writeInChunks(writes);
  }

  Future<void> _writeInChunks(List<StoreWrite> writes) async {
    for (int i = 0; i < writes.length; i += _fanOutChunkSize) {
      final List<StoreWrite> chunk = writes.sublist(
        i,
        min(i + _fanOutChunkSize, writes.length),
      );
      await _store.writeBatch(chunk);
    }
  }
}
