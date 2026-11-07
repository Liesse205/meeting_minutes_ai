import 'package:meeting_minutes_ai/core/utils/map_readers.dart';

/// A member's role inside a group. Roles drive all permission checks.
enum GroupRole {
  owner('Owner'),
  admin('Admin'),
  member('Member');

  const GroupRole(this.label);

  final String label;

  static GroupRole fromDb(Object? value) {
    switch (readString(value).toLowerCase()) {
      case 'owner':
        return GroupRole.owner;
      case 'admin':
        return GroupRole.admin;
      default:
        return GroupRole.member;
    }
  }

  /// Group settings, member management and meeting deletion.
  bool get canManageGroup => this == GroupRole.owner || this == GroupRole.admin;

  bool get canDeleteGroup => this == GroupRole.owner;

  bool get canAssignRoles => this == GroupRole.owner;

  bool get canCreateMeeting => true;

  bool get canInviteMembers => canManageGroup;

  bool get canEditAnyActionItem => canManageGroup;

  bool atLeast(GroupRole other) => index <= other.index;
}

/// A group member document (`groups/{groupId}/members/{userId}`).
class GroupMember {
  const GroupMember({
    required this.userId,
    required this.groupId,
    required this.name,
    required this.email,
    required this.role,
    required this.joinedAt,
    this.photoUrl,
  });

  final String userId;
  final String groupId;
  final String name;
  final String email;
  final GroupRole role;
  final DateTime joinedAt;
  final String? photoUrl;

  bool get isOwner => role == GroupRole.owner;

  factory GroupMember.fromMap(
    String userId,
    String groupId,
    Map<String, dynamic> map,
  ) {
    return GroupMember(
      userId: readString(map['userId'], userId),
      groupId: readString(map['groupId'], groupId),
      name: readString(map['name'], 'Unknown member'),
      email: readString(map['email']),
      role: GroupRole.fromDb(map['role']),
      joinedAt: readDate(map['joinedAt']) ?? DateTime.now(),
      photoUrl: readNullableString(map['photoUrl']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'userId': userId,
    'groupId': groupId,
    'name': name,
    'email': email,
    'role': role.name,
    'joinedAt': joinedAt,
    'photoUrl': photoUrl,
  };

  GroupMember copyWith({
    String? name,
    String? email,
    GroupRole? role,
    String? photoUrl,
  }) {
    return GroupMember(
      userId: userId,
      groupId: groupId,
      name: name ?? this.name,
      email: email ?? this.email,
      role: role ?? this.role,
      joinedAt: joinedAt,
      photoUrl: photoUrl ?? this.photoUrl,
    );
  }
}
