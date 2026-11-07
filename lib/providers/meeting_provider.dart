import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/app_log.dart';
import '../models/action_item.dart';
import '../models/app_user.dart';
import '../models/decision.dart';
import '../models/group.dart';
import '../models/group_member.dart';
import '../models/meeting.dart';
import '../models/minutes_draft.dart';
import '../services/app_services.dart';

/// Live meeting list plus every meeting mutation.
class MeetingProvider extends ChangeNotifier {
  MeetingProvider(this._services);

  final AppServices _services;
  StreamSubscription<List<Meeting>>? _subscription;
  String? _uid;

  List<Meeting> _meetings = const <Meeting>[];
  bool _loading = true;
  String? _error;

  List<Meeting> get meetings => _meetings;
  bool get loading => _loading;
  String? get error => _error;
  String? get uid => _uid;

  void syncUser(AppUser? user) {
    if (user == null) {
      _subscription?.cancel();
      _subscription = null;
      _uid = null;
      _meetings = const <Meeting>[];
      _loading = false;
      notifyListeners();
      return;
    }
    if (_uid == user.uid) return;
    _uid = user.uid;
    _loading = true;
    _error = null;
    _subscription?.cancel();
    _subscription = _services.meetings
        .watchMyMeetings(user.uid)
        .listen(
          (List<Meeting> meetings) {
            _meetings = meetings;
            _loading = false;
            _error = null;
            notifyListeners();
          },
          onError: (Object error) {
            AppLog.e('Meetings stream failed', error);
            _loading = false;
            _error = describeError(error);
            notifyListeners();
          },
        );
    notifyListeners();
  }

  void reload() {
    final String? uid = _uid;
    if (uid == null) return;
    _loading = true;
    _error = null;
    notifyListeners();
    _subscription?.cancel();
    _subscription = _services.meetings
        .watchMyMeetings(uid)
        .listen(
          (List<Meeting> meetings) {
            _meetings = meetings;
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

  List<Meeting> forGroup(String groupId) =>
      _meetings.where((Meeting m) => m.groupId == groupId).toList();

  Meeting? byId(String id) {
    for (final Meeting meeting in _meetings) {
      if (meeting.id == id) return meeting;
    }
    return null;
  }

  Stream<Meeting?> watchMeeting(String id) =>
      _services.meetings.watchMeeting(id);

  Stream<List<Decision>> watchDecisions(String meetingId) =>
      _services.meetings.watchDecisions(meetingId);

  Future<Meeting?> fetch(String id) => _services.meetings.getMeeting(id);

  Future<List<Decision>> decisionsOf(String meetingId) =>
      _services.meetings.getDecisions(meetingId);

  Future<List<ActionItem>> carriedOver(
    String groupId, {
    String? forMeetingId,
  }) => _services.actionItems.getCarriedOverItems(
    groupId,
    forMeetingId: forMeetingId,
  );

  Future<Meeting?> createMeeting({
    required Group group,
    required AppUser createdBy,
    required String title,
    required String description,
    required DateTime scheduledAt,
    required List<GroupMember> participants,
  }) async {
    try {
      return await _services.meetings.createMeeting(
        group: group,
        createdBy: createdBy,
        title: title,
        description: description,
        scheduledAt: scheduledAt,
        participants: participants,
      );
    } catch (error) {
      _error = describeError(error);
      notifyListeners();
      return null;
    }
  }

  Future<String?> deleteMeeting(Meeting meeting, {GroupRole? role}) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.meetings.deleteMeeting(
        meeting: meeting,
        actor: actor,
        role: role,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> recordConsent(Meeting meeting, String uid) async {
    try {
      await _services.meetings.recordConsent(meeting, uid);
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> startRecording(Meeting meeting) async {
    try {
      await _services.meetings.startRecording(meeting);
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  /// Restores a meeting to "scheduled" when a recording is discarded.
  Future<String?> cancelRecording(Meeting meeting) async {
    try {
      await _services.meetings.cancelRecording(meeting);
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> saveRecording(
    Meeting meeting, {
    required int durationSeconds,
  }) async {
    try {
      await _services.meetings.saveRecording(
        meeting,
        durationSeconds: durationSeconds,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> confirmMinutes({
    required Meeting meeting,
    required Group group,
    required MinutesDraft draft,
  }) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.meetings.confirmMinutes(
        meeting: meeting,
        group: group,
        confirmer: actor,
        draft: draft,
      );
      return null;
    } catch (error) {
      return describeError(error);
    }
  }

  Future<String?> deleteRecording(Meeting meeting) async {
    final AppUser? actor = await _currentUser();
    if (actor == null) return 'You are not signed in.';
    try {
      await _services.meetings.deleteRecording(meeting, actor: actor);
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
