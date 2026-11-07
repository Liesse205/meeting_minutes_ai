import 'package:uuid/uuid.dart';

import '../core/errors/app_exception.dart';
import '../core/utils/date_helpers.dart';
import '../core/utils/map_readers.dart';
import '../models/action_item.dart';
import '../models/app_user.dart';
import '../models/decision.dart';
import '../models/group.dart';
import '../models/group_member.dart';
import '../models/meeting.dart';
import '../models/meeting_analysis.dart';
import '../models/minutes_draft.dart';
import 'data/app_data_store.dart';
import 'data/collections.dart';
import 'data/store_query.dart';

/// Creates meetings, records consent, tracks recording/processing state and
/// commits confirmed minutes (decisions + action items).
class MeetingService {
  MeetingService(this._store);

  final AppDataStore _store;
  final Uuid _uuid = const Uuid();

  // ------------------------------------------------------------------- reads

  /// Every meeting the user can access (`memberIds` array-contains the uid).
  Stream<List<Meeting>> watchMyMeetings(String uid) {
    return _store
        .watchQuery(
          const StoreQuery(Db.meetings)
              .where('memberIds', StoreFilterOp.arrayContains, uid)
              .take(250),
        )
        .map(_sort);
  }

  Stream<List<Meeting>> watchGroupMeetings(String groupId) {
    return _store
        .watchQuery(
          const StoreQuery(Db.meetings)
              .where('groupId', StoreFilterOp.isEqualTo, groupId)
              .take(250),
        )
        .map(_sort);
  }

  Stream<Meeting?> watchMeeting(String meetingId) {
    return _store
        .watchDocument(Db.meeting(meetingId))
        .map(
          (Map<String, dynamic>? data) =>
              data == null ? null : Meeting.fromMap(meetingId, data),
        );
  }

  Future<Meeting?> getMeeting(String meetingId) async {
    final Map<String, dynamic>? data = await _store.getDocument(
      Db.meeting(meetingId),
    );
    return data == null ? null : Meeting.fromMap(meetingId, data);
  }

  Stream<List<Decision>> watchDecisions(String meetingId) {
    return _store
        .watchQuery(
          const StoreQuery(Db.decisions)
              .where('meetingId', StoreFilterOp.isEqualTo, meetingId)
              .take(100),
        )
        .map(_mapDecisions);
  }

  Future<List<Decision>> getDecisions(String meetingId) async {
    final List<StoreDocument> docs = await _store.getQuery(
      const StoreQuery(Db.decisions)
          .where('meetingId', StoreFilterOp.isEqualTo, meetingId)
          .take(100),
    );
    return _mapDecisions(docs);
  }

  // ------------------------------------------------------------------ writes

  Future<Meeting> createMeeting({
    required Group group,
    required AppUser createdBy,
    required String title,
    required String description,
    required DateTime scheduledAt,
    required List<GroupMember> participants,
  }) async {
    final String meetingId = _uuid.v4();
    final DateTime now = DateTime.now();
    final List<MeetingParticipant> people = participants
        .map(
          (GroupMember m) => MeetingParticipant(
            userId: m.userId,
            name: m.name,
            email: m.email,
          ),
        )
        .toList();
    if (people.isEmpty) {
      people.add(
        MeetingParticipant(
          userId: createdBy.uid,
          name: createdBy.displayName,
          email: createdBy.email,
        ),
      );
    }
    final Meeting meeting = Meeting(
      id: meetingId,
      groupId: group.id,
      groupName: group.name,
      title: title.trim(),
      description: description.trim(),
      createdBy: createdBy.uid,
      createdByName: createdBy.displayName,
      scheduledAt: scheduledAt,
      createdAt: now,
      updatedAt: now,
      participants: people,
      memberIds: group.memberIds,
      consentUserIds: const <String>[],
    );
    await _store.setDocument(Db.meeting(meetingId), meeting.toMap());
    return meeting;
  }

  Future<void> updateDetails({
    required Meeting meeting,
    required AppUser actor,
    String? title,
    String? description,
    DateTime? scheduledAt,
    List<MeetingParticipant>? participants,
  }) async {
    if (!_canManage(meeting, actor)) {
      throw const PermissionDeniedException(
        'Only the organiser or a group admin can edit this meeting.',
      );
    }
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      if (title != null) 'title': title.trim(),
      if (description != null) 'description': description.trim(),
      'scheduledAt': ?scheduledAt,
      'participants': ?participants
          ?.map((MeetingParticipant p) => p.toMap())
          .toList(),
      'updatedAt': DateTime.now(),
    });
  }

  /// Records a participant's consent to being recorded and processed by AI.
  Future<Meeting> recordConsent(Meeting meeting, String uid) async {
    final List<String> consents = <String>[...meeting.consentUserIds];
    if (!consents.contains(uid)) consents.add(uid);
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      'consentUserIds': consents,
      'consentedAt': DateTime.now(),
      'updatedAt': DateTime.now(),
    });
    return meeting.copyWith(
      consentUserIds: consents,
      consentedAt: DateTime.now(),
    );
  }

  Future<void> startRecording(Meeting meeting) async {
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      'status': MeetingStatus.recording.name,
      'startedAt': DateTime.now(),
      'updatedAt': DateTime.now(),
      'processingError': null,
    });
  }

  /// Restores the meeting when a recording is discarded before processing.
  Future<void> cancelRecording(Meeting meeting) async {
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      'status': MeetingStatus.scheduled.name,
      'startedAt': null,
      'updatedAt': DateTime.now(),
    });
  }

  /// Persists the finished recording and switches the meeting to "processing".
  Future<void> saveRecording(
    Meeting meeting, {
    required int durationSeconds,
    String? storagePath,
    String? audioUrl,
  }) async {
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      'status': MeetingStatus.processing.name,
      'durationSeconds': durationSeconds,
      'audioStoragePath': storagePath,
      'audioUrl': audioUrl,
      'endedAt': DateTime.now(),
      'transcriptStatus': ProcessingStatus.processing.name,
      'updatedAt': DateTime.now(),
      'processingError': null,
    });
  }

  Future<void> markStage(
    Meeting meeting, {
    ProcessingStatus? transcript,
    ProcessingStatus? analysis,
  }) async {
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      if (transcript != null) 'transcriptStatus': transcript.name,
      if (analysis != null) 'analysisStatus': analysis.name,
      'status': MeetingStatus.processing.name,
      'updatedAt': DateTime.now(),
    });
  }

  Future<void> markProcessingFailed(Meeting meeting, String message) async {
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      'processingError': message,
      'updatedAt': DateTime.now(),
    });
  }

  /// Stores the unconfirmed AI draft on the meeting so the review screen can be
  /// reopened after a restart. Nothing here is a confirmed decision yet.
  Future<void> saveAnalysisDraft(
    Meeting meeting,
    MeetingAnalysis analysis, {
    required List<String> memberIds,
  }) async {
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      'analysisDraft': analysis.toMap(),
      'analysisStatus': ProcessingStatus.ready.name,
      'transcriptStatus': ProcessingStatus.ready.name,
      'status': MeetingStatus.processing.name,
      'summary': analysis.summary,
      'keyPoints': analysis.keyPoints,
      'openQuestions': analysis.openQuestions,
      'aiModel': analysis.model,
      'memberIds': memberIds,
      'processingError': null,
      'updatedAt': DateTime.now(),
    });
  }

  /// Commits the reviewed minutes: writes confirmed decisions and action items,
  /// updates the meeting and marks it completed — all in one batch.
  Future<void> confirmMinutes({
    required Meeting meeting,
    required Group group,
    required AppUser confirmer,
    required MinutesDraft draft,
  }) async {
    if (meeting.minutesConfirmed) {
      throw const AppException('These minutes have already been confirmed.');
    }
    final String? validationError = draft.validate();
    if (validationError != null) throw AppException(validationError);

    final DateTime now = DateTime.now();
    final List<StoreWrite> writes = <StoreWrite>[];

    // Replace any previous (unconfirmed) output for this meeting.
    final List<StoreDocument> oldDecisions = await _store.getQuery(
      const StoreQuery(Db.decisions)
          .where('meetingId', StoreFilterOp.isEqualTo, meeting.id),
    );
    writes.addAll(
      oldDecisions.map(
        (StoreDocument d) => StoreWrite.delete(Db.decision(d.id)),
      ),
    );
    final List<StoreDocument> oldActions = await _store.getQuery(
      const StoreQuery(Db.actionItems)
          .where('meetingId', StoreFilterOp.isEqualTo, meeting.id),
    );
    writes.addAll(
      oldActions.map(
        (StoreDocument d) => StoreWrite.delete(Db.actionItem(d.id)),
      ),
    );

    for (final String text in draft.decisions) {
      final String id = _uuid.v4();
      final Decision decision = Decision(
        id: id,
        meetingId: meeting.id,
        groupId: meeting.groupId,
        text: text.trim(),
        confirmed: true,
        createdAt: now,
        confirmedAt: now,
        createdBy: confirmer.uid,
        memberIds: group.memberIds,
      );
      writes.add(StoreWrite.set(Db.decision(id), decision.toMap()));
    }

    for (final ActionItemDraft draftItem in draft.actionItems) {
      final String id = _uuid.v4();
      final ActionItem item = ActionItem(
        id: id,
        groupId: meeting.groupId,
        groupName: group.name,
        meetingId: meeting.id,
        meetingTitle: meeting.title,
        meetingDate: meeting.scheduledAt,
        description: draftItem.description.trim(),
        ownerId: draftItem.ownerId,
        ownerName: draftItem.ownerName,
        dueDate: draftItem.dueDate == null
            ? null
            : AppDate.startOfDay(draftItem.dueDate!),
        status: draftItem.status,
        createdAt: now,
        updatedAt: now,
        createdBy: confirmer.uid,
        confirmed: true,
        source: draftItem.fromAi ? ActionSource.ai : ActionSource.manual,
        memberIds: group.memberIds,
        completedAt: draftItem.status == ActionStatus.done ? now : null,
      );
      writes.add(StoreWrite.set(Db.actionItem(id), item.toMap()));
    }

    writes.add(
      StoreWrite.update(Db.meeting(meeting.id), <String, dynamic>{
        'summary': draft.summary.trim(),
        'keyPoints': draft.keyPoints,
        'openQuestions': draft.openQuestions,
        'analysisDraft': null,
        'analysisStatus': ProcessingStatus.ready.name,
        'minutesConfirmed': true,
        'confirmedAt': now,
        'confirmedBy': confirmer.uid,
        'status': MeetingStatus.completed.name,
        'memberIds': group.memberIds,
        'updatedAt': now,
      }),
    );

    await _store.writeBatch(writes);
  }

  Future<void> deleteMeeting({
    required Meeting meeting,
    required AppUser actor,
    GroupRole? role,
  }) async {
    if (!_canManage(meeting, actor, role: role)) {
      throw const PermissionDeniedException(
        'Only the organiser or a group admin can delete this meeting.',
      );
    }
    final List<StoreWrite> writes = <StoreWrite>[
      StoreWrite.delete(Db.meeting(meeting.id)),
      StoreWrite.delete(Db.transcript(meeting.id)),
    ];
    for (final StoreDocument d in await _store.getQuery(
      const StoreQuery(Db.decisions)
          .where('meetingId', StoreFilterOp.isEqualTo, meeting.id),
    )) {
      writes.add(StoreWrite.delete(Db.decision(d.id)));
    }
    await _store.writeBatch(writes);
  }

  /// Removes the stored audio reference (the transcript is kept).
  Future<void> deleteRecording(
    Meeting meeting, {
    required AppUser actor,
  }) async {
    if (!_canManage(meeting, actor)) {
      throw const PermissionDeniedException(
        'Only the organiser or a group admin can delete the recording.',
      );
    }
    await _store.updateDocument(Db.meeting(meeting.id), <String, dynamic>{
      'audioStoragePath': null,
      'audioUrl': null,
      'updatedAt': DateTime.now(),
    });
  }

  // ---------------------------------------------------------------- internals

  bool _canManage(Meeting meeting, AppUser actor, {GroupRole? role}) {
    if (meeting.createdBy == actor.uid) return true;
    return role?.canManageGroup ?? false;
  }

  List<Meeting> _sort(List<StoreDocument> docs) {
    final List<Meeting> meetings =
        docs.map((StoreDocument d) => Meeting.fromMap(d.id, d.data)).toList()
          ..sort(
            (Meeting a, Meeting b) => b.scheduledAt.compareTo(a.scheduledAt),
          );
    return meetings;
  }

  List<Decision> _mapDecisions(List<StoreDocument> docs) {
    final List<Decision> decisions =
        docs.map((StoreDocument d) => Decision.fromMap(d.id, d.data)).toList()
          ..sort(
            (Decision a, Decision b) => a.createdAt.compareTo(b.createdAt),
          );
    return decisions;
  }

  /// Reads a meeting directly (used by deep links / search navigation).
  Future<Meeting> requireMeeting(String meetingId) async {
    final Meeting? meeting = await getMeeting(meetingId);
    if (meeting == null) {
      throw const NotFoundException('This meeting no longer exists.');
    }
    return meeting;
  }

  /// Resolves the stored audio URL, if any.
  String? audioUrlOf(Meeting meeting) => readNullableString(meeting.audioUrl);
}
