import 'package:uuid/uuid.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/date_helpers.dart';
import '../models/action_item.dart';
import '../models/group_member.dart';
import 'data/app_data_store.dart';
import 'data/collections.dart';
import 'data/store_query.dart';

/// Reads and mutates action items, enforcing the permission rules.
class ActionItemService {
  ActionItemService(this._store);

  final AppDataStore _store;

  /// Everything the user is allowed to see, live. Sorting puts open work first,
  /// then in-progress, then completed; within a group, earliest deadline wins.
  Stream<List<ActionItem>> watchAccessible(String uid) {
    return _store
        .watchQuery(
          const StoreQuery(Db.actionItems)
              .where('memberIds', StoreFilterOp.arrayContains, uid)
              .take(400),
        )
        .map(_sort);
  }

  Stream<List<ActionItem>> watchGroup(String groupId) {
    return _store
        .watchQuery(
          const StoreQuery(Db.actionItems)
              .where('groupId', StoreFilterOp.isEqualTo, groupId)
              .take(400),
        )
        .map(_sort);
  }

  Stream<List<ActionItem>> watchMeeting(String meetingId) {
    return _store
        .watchQuery(
          const StoreQuery(Db.actionItems)
              .where('meetingId', StoreFilterOp.isEqualTo, meetingId)
              .take(200),
        )
        .map(_sort);
  }

  Future<List<ActionItem>> getMeetingItems(String meetingId) async {
    final List<StoreDocument> docs = await _store.getQuery(
      const StoreQuery(Db.actionItems)
          .where('meetingId', StoreFilterOp.isEqualTo, meetingId)
          .take(200),
    );
    return _sort(docs);
  }

  /// Unfinished tasks from a group's earlier meetings — the "carry over" feed.
  ///
  /// The original documents are returned untouched (same owner, deadline, status
  /// and meeting link); nothing is duplicated.
  Future<List<ActionItem>> getCarriedOverItems(
    String groupId, {
    String? forMeetingId,
  }) async {
    final List<StoreDocument> docs = await _store.getQuery(
      const StoreQuery(Db.actionItems)
          .where('groupId', StoreFilterOp.isEqualTo, groupId)
          .take(400),
    );
    final List<ActionItem> items = _sort(docs);
    return ActionItemPermissions.carriedOver(items, forMeetingId ?? '');
  }

  Future<ActionItem> createItem({
    required String groupId,
    required String groupName,
    required String meetingId,
    required String meetingTitle,
    required DateTime? meetingDate,
    required String description,
    required List<String> memberIds,
    String? ownerId,
    String? ownerName,
    DateTime? dueDate,
    ActionStatus status = ActionStatus.open,
    ActionSource source = ActionSource.manual,
    String? createdBy,
  }) async {
    final String id = _newId();
    final DateTime now = DateTime.now();
    final ActionItem item = ActionItem(
      id: id,
      groupId: groupId,
      groupName: groupName,
      meetingId: meetingId,
      meetingTitle: meetingTitle,
      meetingDate: meetingDate,
      description: description.trim(),
      ownerId: ownerId,
      ownerName: ownerName,
      dueDate: dueDate == null ? null : AppDate.startOfDay(dueDate),
      status: status,
      createdAt: now,
      updatedAt: now,
      createdBy: createdBy,
      confirmed: source == ActionSource.manual,
      source: source,
      memberIds: memberIds,
      completedAt: status == ActionStatus.done ? now : null,
    );
    await _store.setDocument(Db.actionItem(id), item.toMap());
    return item;
  }

  Future<void> updateStatus({
    required ActionItem item,
    required ActionStatus status,
    required String actorId,
    required GroupRole? role,
  }) async {
    if (!ActionItemPermissions.canChangeStatus(
      item,
      uid: actorId,
      role: role,
    )) {
      throw const PermissionDeniedException(
        'You can only update tasks that are assigned to you.',
      );
    }
    final DateTime now = DateTime.now();
    await _store.updateDocument(Db.actionItem(item.id), <String, dynamic>{
      'status': status.name,
      'completedAt': status == ActionStatus.done ? now : null,
      'updatedAt': now,
      'updatedBy': actorId,
    });
  }

  Future<void> updateDetails({
    required ActionItem item,
    required String actorId,
    required GroupRole? role,
    String? description,
    String? ownerId,
    String? ownerName,
    DateTime? dueDate,
    bool clearOwner = false,
    bool clearDueDate = false,
  }) async {
    if (!ActionItemPermissions.canEditDetails(item, uid: actorId, role: role)) {
      throw const PermissionDeniedException(
        'Only group admins can edit the details of this task.',
      );
    }
    await _store.updateDocument(Db.actionItem(item.id), <String, dynamic>{
      if (description != null) 'description': description.trim(),
      if (clearOwner) 'ownerId': null,
      if (clearOwner) 'ownerName': null,
      if (!clearOwner && ownerId != null) 'ownerId': ownerId,
      if (!clearOwner && ownerName != null) 'ownerName': ownerName,
      if (clearDueDate) 'dueDate': null,
      if (!clearDueDate && dueDate != null)
        'dueDate': AppDate.startOfDay(dueDate),
      'updatedAt': DateTime.now(),
      'updatedBy': actorId,
    });
  }

  Future<void> deleteItem({
    required ActionItem item,
    required String actorId,
    required GroupRole? role,
  }) async {
    if (!ActionItemPermissions.canDelete(item, uid: actorId, role: role)) {
      throw const PermissionDeniedException(
        'Only group admins can delete tasks.',
      );
    }
    await _store.deleteDocument(Db.actionItem(item.id));
  }

  List<ActionItem> _sort(List<StoreDocument> docs) {
    final List<ActionItem> items = docs
        .map((StoreDocument d) => ActionItem.fromMap(d.id, d.data))
        .toList();
    items.sort(_compare);
    return items;
  }

  int _compare(ActionItem a, ActionItem b) {
    if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
    if (a.status != b.status) return a.status.index.compareTo(b.status.index);
    final DateTime aDue = a.dueDate ?? DateTime(9999);
    final DateTime bDue = b.dueDate ?? DateTime(9999);
    final int byDue = aDue.compareTo(bDue);
    if (byDue != 0) return byDue;
    return b.updatedAt.compareTo(a.updatedAt);
  }

  String _newId() => const Uuid().v4();

  /// All items for a group, one-shot (used by the progress dashboard).
  Future<List<ActionItem>> getGroupItems(String groupId) async {
    return _sort(
      await _store.getQuery(
        const StoreQuery(Db.actionItems)
            .where('groupId', StoreFilterOp.isEqualTo, groupId)
            .take(400),
      ),
    );
  }
}
