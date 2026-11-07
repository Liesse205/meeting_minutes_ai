import 'package:meeting_minutes_ai/core/utils/map_readers.dart';
import 'package:meeting_minutes_ai/models/group_member.dart';

/// A team workspace document (`groups/{groupId}`).
///
/// `memberIds` is denormalised onto the group document so that Firestore
/// security rules and "my groups" queries can be answered without extra reads.
class Group {
  const Group({
    required this.id,
    required this.name,
    required this.ownerId,
    required this.ownerName,
    required this.memberIds,
    required this.createdAt,
    this.description = '',
    this.inviteCode = '',
    this.adminIds = const <String>[],
    this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final String ownerId;
  final String ownerName;
  final List<String> memberIds;
  final String inviteCode;
  final DateTime createdAt;

  /// Denormalised admin list so a role check never needs an extra read (and
  /// Firestore rules can authorise with the group document alone).
  final List<String> adminIds;
  final DateTime? updatedAt;

  int get memberCount => memberIds.length;

  bool contains(String uid) => memberIds.contains(uid) || ownerId == uid;

  GroupRole roleOf(String uid) {
    if (uid == ownerId) return GroupRole.owner;
    if (adminIds.contains(uid)) return GroupRole.admin;
    return GroupRole.member;
  }

  bool isOwner(String uid) => uid == ownerId;

  factory Group.fromMap(String id, Map<String, dynamic> map) {
    final List<String> members = readStringList(map['memberIds'])
        .toSet()
        .toList();
    final String ownerId = readString(map['ownerId']);
    if (ownerId.isNotEmpty && !members.contains(ownerId)) {
      members.insert(0, ownerId);
    }
    return Group(
      id: readString(map['id'], id),
      name: readString(map['name'], 'Untitled group'),
      description: readString(map['description']),
      ownerId: ownerId,
      ownerName: readString(map['ownerName']),
      memberIds: members,
      inviteCode: readString(map['inviteCode']),
      adminIds: readStringList(map['adminIds']),
      createdAt: readDate(map['createdAt']) ?? DateTime.now(),
      updatedAt: readDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
    'ownerId': ownerId,
    'ownerName': ownerName,
    'memberIds': memberIds,
    'inviteCode': inviteCode,
    'adminIds': adminIds,
    'createdAt': createdAt,
    'updatedAt': updatedAt ?? DateTime.now(),
  };

  Group copyWith({
    String? name,
    String? description,
    List<String>? memberIds,
    String? inviteCode,
    String? ownerName,
    List<String>? adminIds,
  }) {
    return Group(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      ownerId: ownerId,
      ownerName: ownerName ?? this.ownerName,
      memberIds: memberIds ?? this.memberIds,
      inviteCode: inviteCode ?? this.inviteCode,
      adminIds: adminIds ?? this.adminIds,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }
}
