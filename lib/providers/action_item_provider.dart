import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/app_log.dart';
import '../models/action_item.dart';
import '../models/app_user.dart';
import '../models/group_member.dart';
import '../services/app_services.dart';

/// Live action items for every group the user belongs to.
///
/// "My tasks" and per-group/per-meeting views are derived from this single
/// stream, so a status change is instantly reflected on every screen.
class ActionItemProvider extends ChangeNotifier {
  ActionItemProvider(this._services);

  final AppServices _services;
  StreamSubscription<List<ActionItem>>? _subscription;
  String? _uid;

  List<ActionItem> _items = const <ActionItem>[];
  bool _loading = true;
  String? _error;

  List<ActionItem> get items => _items;
  bool get loading => _loading;
  String? get error => _error;
  String? get uid => _uid;

  List<ActionItem> get myItems =>
      _items.where((ActionItem item) => item.ownerId == _uid).toList();

  List<ActionItem> get myOutstanding =>
      myItems.where((ActionItem item) => !item.isDone).toList();

  List<ActionItem> get myOverdue =>
      myItems.where((ActionItem item) => item.isOverdue).toList();

  List<ActionItem> forGroup(String groupId) =>
      _items.where((ActionItem item) => item.groupId == groupId).toList();

  List<ActionItem> forMeeting(String meetingId) =>
      _items.where((ActionItem item) => item.meetingId == meetingId).toList();

  void reload() {
    final String? uid = _uid;
    if (uid == null) return;
    _loading = true;
    _error = null;
    notifyListeners();
    _subscription?.cancel();
    _subscription = _services.actionItems
        .watchAccessible(uid)
        .listen(
          (List<ActionItem> items) {
            _items = items;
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

  void syncUser(AppUser? user) {
    if (user == null) {
      _subscription?.cancel();
      _subscription = null;
      _uid = null;
      _items = const <ActionItem>[];
      _loading = false;
      notifyListeners();
      return;
    }
    if (_uid == user.uid) return;
    _uid = user.uid;
    _loading = true;
    _error = null;
    _subscription?.cancel();
    _subscription = _services.actionItems
        .watchAccessible(user.uid)
        .listen(
          (List<ActionItem> items) {
            _items = items;
            _loading = false;
            _error = null;
            notifyListeners();
          },
          onError: (Object error) {
            AppLog.e('Action items stream failed', error);
            _loading = false;
            _error = describeError(error);
            notifyListeners();
          },
        );
    notifyListeners();
  }

  Future<String?> updateStatus({
    required ActionItem item,
    required ActionStatus status,
    required GroupRole? role,
  }) async {
    final String? uid = _uid;
    if (uid == null) return 'You are not signed in.';
    if (item.status == status) return null;
    try {
      await _services.actionItems.updateStatus(
        item: item,
        status: status,
        actorId: uid,
        role: role,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> updateDetails({
    required ActionItem item,
    required GroupRole? role,
    String? description,
    String? ownerId,
    String? ownerName,
    DateTime? dueDate,
    bool clearOwner = false,
    bool clearDueDate = false,
  }) async {
    final String? uid = _uid;
    if (uid == null) return 'You are not signed in.';
    try {
      await _services.actionItems.updateDetails(
        item: item,
        actorId: uid,
        role: role,
        description: description,
        ownerId: ownerId,
        ownerName: ownerName,
        dueDate: dueDate,
        clearOwner: clearOwner,
        clearDueDate: clearDueDate,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> deleteItem({
    required ActionItem item,
    required GroupRole? role,
  }) async {
    final String? uid = _uid;
    if (uid == null) return 'You are not signed in.';
    try {
      await _services.actionItems.deleteItem(
        item: item,
        actorId: uid,
        role: role,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
