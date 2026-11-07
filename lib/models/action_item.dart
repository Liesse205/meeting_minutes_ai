import 'package:meeting_minutes_ai/core/utils/date_helpers.dart';
import 'package:meeting_minutes_ai/core/utils/map_readers.dart';
import 'package:meeting_minutes_ai/models/group_member.dart';

/// The three required action-item states.
enum ActionStatus {
  open('Open', 'To do'),
  inProgress('In Progress', 'Being worked on'),
  done('Done', 'Completed');

  const ActionStatus(this.label, this.description);

  final String label;
  final String description;

  bool get isDone => this == ActionStatus.done;

  static ActionStatus fromDb(Object? value) {
    switch (readString(value).toLowerCase().replaceAll('_', ' ')) {
      case 'done':
      case 'completed':
      case 'complete':
      case 'closed':
        return ActionStatus.done;
      case 'in progress':
      case 'inprogress':
      case 'ongoing':
      case 'started':
      case 'doing':
        return ActionStatus.inProgress;
      default:
        return ActionStatus.open;
    }
  }
}

/// Where the action item came from.
enum ActionSource {
  ai,
  manual;

  static ActionSource fromDb(Object? value) =>
      readString(value).toLowerCase() == 'ai'
      ? ActionSource.ai
      : ActionSource.manual;
}

/// A trackable task extracted from a meeting (`actionItems/{actionItemId}`).
class ActionItem {
  const ActionItem({
    required this.id,
    required this.groupId,
    required this.description,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.groupName = '',
    this.meetingId = '',
    this.meetingTitle = '',
    this.meetingDate,
    this.ownerId,
    this.ownerName,
    this.dueDate,
    this.createdBy,
    this.confirmed = false,
    this.source = ActionSource.manual,
    this.memberIds = const <String>[],
    this.completedAt,
  });

  final String id;
  final String groupId;
  final String groupName;
  final String meetingId;
  final String meetingTitle;
  final DateTime? meetingDate;
  final String description;
  final String? ownerId;
  final String? ownerName;
  final DateTime? dueDate;
  final ActionStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? createdBy;
  final bool confirmed;
  final ActionSource source;

  /// Group members at the time the item was written. Denormalised so that
  /// "everything I can see" is one `array-contains` query and so Firestore
  /// rules can authorise access without extra reads.
  final List<String> memberIds;
  final DateTime? completedAt;

  bool get isDone => status.isDone;

  bool get isUnfinished => !status.isDone;

  bool get isOverdue => AppDate.isOverdue(dueDate, isDone: isDone);

  bool get isDueToday => !isDone && AppDate.isToday(dueDate);

  bool get isUnassigned => ownerId == null || ownerId!.isEmpty;

  String get ownerLabel => (ownerName != null && ownerName!.trim().isNotEmpty)
      ? ownerName!
      : 'Unassigned';

  bool isOwnedBy(String uid) => ownerId == uid;

  /// True when this task was created during an earlier meeting than [meetingId].
  bool belongsToOtherMeetingThan(String otherMeetingId) =>
      meetingId.isNotEmpty && meetingId != otherMeetingId;

  factory ActionItem.fromMap(String id, Map<String, dynamic> map) {
    return ActionItem(
      id: readString(map['id'], id),
      groupId: readString(map['groupId']),
      groupName: readString(map['groupName']),
      meetingId: readString(map['meetingId']),
      meetingTitle: readString(map['meetingTitle']),
      meetingDate: readDate(map['meetingDate']),
      description: readString(map['description']),
      ownerId: readNullableString(map['ownerId']),
      ownerName: readNullableString(map['ownerName']),
      dueDate: readDate(map['dueDate']),
      status: ActionStatus.fromDb(map['status']),
      createdAt: readDate(map['createdAt']) ?? DateTime.now(),
      updatedAt: readDate(map['updatedAt']) ?? DateTime.now(),
      createdBy: readNullableString(map['createdBy']),
      confirmed: readBool(map['confirmed'], fallback: true),
      source: ActionSource.fromDb(map['source']),
      memberIds: readStringList(map['memberIds']),
      completedAt: readDate(map['completedAt']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'groupId': groupId,
    'groupName': groupName,
    'meetingId': meetingId,
    'meetingTitle': meetingTitle,
    'meetingDate': meetingDate,
    'description': description,
    'ownerId': ownerId,
    'ownerName': ownerName,
    'dueDate': dueDate,
    'status': status.name,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'createdBy': createdBy,
    'confirmed': confirmed,
    'source': source.name,
    'memberIds': memberIds,
    'completedAt': completedAt,
  };

  ActionItem copyWith({
    String? description,
    String? ownerId,
    String? ownerName,
    bool clearOwner = false,
    DateTime? dueDate,
    bool clearDueDate = false,
    ActionStatus? status,
    DateTime? updatedAt,
    bool? confirmed,
    String? groupName,
    String? meetingTitle,
    DateTime? meetingDate,
    List<String>? memberIds,
  }) {
    final DateTime nextUpdated = updatedAt ?? DateTime.now();
    return ActionItem(
      id: id,
      groupId: groupId,
      groupName: groupName ?? this.groupName,
      meetingId: meetingId,
      meetingTitle: meetingTitle ?? this.meetingTitle,
      meetingDate: meetingDate ?? this.meetingDate,
      description: description ?? this.description,
      ownerId: clearOwner ? null : (ownerId ?? this.ownerId),
      ownerName: clearOwner ? null : (ownerName ?? this.ownerName),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: nextUpdated,
      createdBy: createdBy,
      confirmed: confirmed ?? this.confirmed,
      source: source,
      memberIds: memberIds ?? this.memberIds,
      completedAt: status == null
          ? completedAt
          : (status == ActionStatus.done ? (completedAt ?? nextUpdated) : null),
    );
  }
}

/// Permission rules for action items, kept out of widgets so they can be tested.
abstract final class ActionItemPermissions {
  /// Group owners/admins can edit anything in their group.
  /// A regular member may only change the status of a task assigned to them.
  static bool canChangeStatus(
    ActionItem item, {
    required String uid,
    required GroupRole? role,
  }) {
    if (role == null) return false;
    if (role.canEditAnyActionItem) return true;
    return item.isOwnedBy(uid);
  }

  static bool canEditDetails(
    ActionItem item, {
    required String uid,
    required GroupRole? role,
  }) {
    if (role == null) return false;
    return role.canEditAnyActionItem;
  }

  static bool canDelete(
    ActionItem item, {
    required String uid,
    required GroupRole? role,
  }) {
    if (role == null) return false;
    return role.canManageGroup;
  }

  /// Unfinished work from earlier meetings, in the order it should be shown.
  static List<ActionItem> carriedOver(
    List<ActionItem> groupItems,
    String newMeetingId,
  ) {
    final List<ActionItem> unfinished = groupItems
        .where(
          (ActionItem item) =>
              item.isUnfinished && item.belongsToOtherMeetingThan(newMeetingId),
        )
        .toList();
    unfinished.sort((ActionItem a, ActionItem b) {
      final DateTime aDue = a.dueDate ?? DateTime(9999);
      final DateTime bDue = b.dueDate ?? DateTime(9999);
      return aDue.compareTo(bDue);
    });
    return unfinished;
  }
}
