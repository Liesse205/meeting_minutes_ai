import 'package:meeting_minutes_ai/core/utils/date_helpers.dart';
import 'package:meeting_minutes_ai/core/utils/map_readers.dart';

/// Lifecycle of a meeting record.
enum MeetingStatus {
  scheduled('Scheduled'),
  recording('Recording'),
  processing('Processing'),
  completed('Completed');

  const MeetingStatus(this.label);

  final String label;

  static MeetingStatus fromDb(Object? value) {
    switch (readString(value).toLowerCase()) {
      case 'recording':
        return MeetingStatus.recording;
      case 'processing':
        return MeetingStatus.processing;
      case 'completed':
      case 'ready':
        return MeetingStatus.completed;
      default:
        return MeetingStatus.scheduled;
    }
  }
}

/// Status of an asynchronous job (transcription or AI analysis).
enum ProcessingStatus {
  none('Not started'),
  processing('Processing'),
  ready('Ready'),
  failed('Failed');

  const ProcessingStatus(this.label);

  final String label;

  bool get isProcessing => this == ProcessingStatus.processing;

  bool get isReady => this == ProcessingStatus.ready;

  bool get isFailed => this == ProcessingStatus.failed;

  static ProcessingStatus fromDb(Object? value) {
    switch (readString(value).toLowerCase()) {
      case 'processing':
      case 'running':
        return ProcessingStatus.processing;
      case 'ready':
      case 'completed':
      case 'done':
        return ProcessingStatus.ready;
      case 'failed':
      case 'error':
        return ProcessingStatus.failed;
      default:
        return ProcessingStatus.none;
    }
  }
}

/// A person invited to / present in a meeting. Stored inline on the meeting
/// document because it is a small, immutable snapshot.
class MeetingParticipant {
  const MeetingParticipant({
    required this.userId,
    required this.name,
    this.email = '',
  });

  final String userId;
  final String name;
  final String email;

  factory MeetingParticipant.fromMap(Map<String, dynamic> map) =>
      MeetingParticipant(
        userId: readString(map['userId']),
        name: readString(map['name'], 'Unknown'),
        email: readString(map['email']),
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'userId': userId,
    'name': name,
    'email': email,
  };
}

/// A meeting document (`meetings/{meetingId}`).
class Meeting {
  const Meeting({
    required this.id,
    required this.groupId,
    required this.title,
    required this.createdBy,
    required this.createdAt,
    required this.scheduledAt,
    this.groupName = '',
    this.description = '',
    this.createdByName = '',
    this.status = MeetingStatus.scheduled,
    this.participants = const <MeetingParticipant>[],
    this.memberIds = const <String>[],
    this.consentUserIds = const <String>[],
    this.consentedAt,
    this.durationSeconds = 0,
    this.audioStoragePath,
    this.audioUrl,
    this.transcriptStatus = ProcessingStatus.none,
    this.analysisStatus = ProcessingStatus.none,
    this.summary = '',
    this.keyPoints = const <String>[],
    this.openQuestions = const <String>[],
    this.analysisDraft,
    this.minutesConfirmed = false,
    this.confirmedAt,
    this.confirmedBy,
    this.processingError,
    this.aiModel,
    this.updatedAt,
    this.startedAt,
    this.endedAt,
  });

  final String id;
  final String groupId;
  final String groupName;
  final String title;
  final String description;
  final String createdBy;
  final String createdByName;
  final DateTime scheduledAt;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final MeetingStatus status;
  final List<MeetingParticipant> participants;

  /// Snapshot of the group members at meeting creation time.
  /// Denormalised so "my meetings" is a single `array-contains` query and so
  /// security rules can authorise a read without an extra lookup.
  final List<String> memberIds;
  final List<String> consentUserIds;
  final DateTime? consentedAt;
  final int durationSeconds;
  final String? audioStoragePath;
  final String? audioUrl;
  final ProcessingStatus transcriptStatus;
  final ProcessingStatus analysisStatus;
  final String summary;
  final List<String> keyPoints;
  final List<String> openQuestions;

  /// Unconfirmed AI output kept on the document so the review screen survives a
  /// restart. It becomes `decisions` + `actionItems` documents once confirmed.
  final Map<String, dynamic>? analysisDraft;
  final bool minutesConfirmed;
  final DateTime? confirmedAt;
  final String? confirmedBy;
  final String? processingError;
  final String? aiModel;

  int get participantCount => participants.length;

  bool get isCompleted => status == MeetingStatus.completed;

  bool get hasRecording =>
      (audioStoragePath ?? '').isNotEmpty || (audioUrl ?? '').isNotEmpty;

  bool get isProcessing =>
      status == MeetingStatus.processing ||
      transcriptStatus.isProcessing ||
      analysisStatus.isProcessing;

  bool get needsReview => analysisStatus.isReady && !minutesConfirmed;

  bool hasConsentFrom(String uid) => consentUserIds.contains(uid);

  String get durationLabel =>
      durationSeconds <= 0 ? '—' : AppDate.durationFromSeconds(durationSeconds);

  bool isOwnedBy(String uid) => createdBy == uid;

  bool includesParticipant(String uid) =>
      participants.any((MeetingParticipant p) => p.userId == uid);

  factory Meeting.fromMap(String id, Map<String, dynamic> map) {
    final List<MeetingParticipant> people = readMapList(map['participants'])
        .map(MeetingParticipant.fromMap)
        .where((MeetingParticipant p) => p.userId.isNotEmpty)
        .toList();
    final Object? draft = map['analysisDraft'];
    return Meeting(
      id: readString(map['id'], id),
      groupId: readString(map['groupId']),
      groupName: readString(map['groupName']),
      title: readString(map['title'], 'Untitled meeting'),
      description: readString(map['description']),
      createdBy: readString(map['createdBy']),
      createdByName: readString(map['createdByName']),
      scheduledAt:
          readDate(map['scheduledAt']) ??
          readDate(map['createdAt']) ??
          DateTime.now(),
      createdAt: readDate(map['createdAt']) ?? DateTime.now(),
      updatedAt: readDate(map['updatedAt']),
      startedAt: readDate(map['startedAt']),
      endedAt: readDate(map['endedAt']),
      status: MeetingStatus.fromDb(map['status']),
      participants: people,
      memberIds: readStringList(map['memberIds']),
      consentUserIds: readStringList(map['consentUserIds']),
      consentedAt: readDate(map['consentedAt']),
      durationSeconds: readInt(map['durationSeconds']),
      audioStoragePath: readNullableString(map['audioStoragePath']),
      audioUrl: readNullableString(map['audioUrl']),
      transcriptStatus: ProcessingStatus.fromDb(map['transcriptStatus']),
      analysisStatus: ProcessingStatus.fromDb(map['analysisStatus']),
      summary: readString(map['summary']),
      keyPoints: readStringList(map['keyPoints']),
      openQuestions: readStringList(map['openQuestions']),
      analysisDraft: draft is Map
          ? draft.map(
              (Object? key, Object? value) => MapEntry(key.toString(), value),
            )
          : null,
      minutesConfirmed: readBool(map['minutesConfirmed']),
      confirmedAt: readDate(map['confirmedAt']),
      confirmedBy: readNullableString(map['confirmedBy']),
      processingError: readNullableString(map['processingError']),
      aiModel: readNullableString(map['aiModel']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'groupId': groupId,
    'groupName': groupName,
    'title': title,
    'description': description,
    'createdBy': createdBy,
    'createdByName': createdByName,
    'scheduledAt': scheduledAt,
    'createdAt': createdAt,
    'updatedAt': updatedAt ?? DateTime.now(),
    'startedAt': startedAt,
    'endedAt': endedAt,
    'status': status.name,
    'participants': participants
        .map((MeetingParticipant p) => p.toMap())
        .toList(),
    'memberIds': memberIds,
    'consentUserIds': consentUserIds,
    'consentedAt': consentedAt,
    'durationSeconds': durationSeconds,
    'audioStoragePath': audioStoragePath,
    'audioUrl': audioUrl,
    'transcriptStatus': transcriptStatus.name,
    'analysisStatus': analysisStatus.name,
    'summary': summary,
    'keyPoints': keyPoints,
    'openQuestions': openQuestions,
    'analysisDraft': analysisDraft,
    'minutesConfirmed': minutesConfirmed,
    'confirmedAt': confirmedAt,
    'confirmedBy': confirmedBy,
    'processingError': processingError,
    'aiModel': aiModel,
  };

  Meeting copyWith({
    String? title,
    String? description,
    String? groupName,
    DateTime? scheduledAt,
    List<MeetingParticipant>? participants,
    List<String>? memberIds,
    MeetingStatus? status,
    List<String>? consentUserIds,
    DateTime? consentedAt,
    int? durationSeconds,
    String? audioStoragePath,
    String? audioUrl,
    ProcessingStatus? transcriptStatus,
    ProcessingStatus? analysisStatus,
    String? summary,
    List<String>? keyPoints,
    List<String>? openQuestions,
    Map<String, dynamic>? analysisDraft,
    bool clearAnalysisDraft = false,
    bool? minutesConfirmed,
    DateTime? confirmedAt,
    String? confirmedBy,
    String? processingError,
    bool clearProcessingError = false,
    String? aiModel,
    DateTime? startedAt,
    DateTime? endedAt,
    DateTime? updatedAt,
  }) {
    return Meeting(
      id: id,
      groupId: groupId,
      groupName: groupName ?? this.groupName,
      title: title ?? this.title,
      description: description ?? this.description,
      createdBy: createdBy,
      createdByName: createdByName,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      status: status ?? this.status,
      participants: participants ?? this.participants,
      memberIds: memberIds ?? this.memberIds,
      consentUserIds: consentUserIds ?? this.consentUserIds,
      consentedAt: consentedAt ?? this.consentedAt,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      audioStoragePath: audioStoragePath ?? this.audioStoragePath,
      audioUrl: audioUrl ?? this.audioUrl,
      transcriptStatus: transcriptStatus ?? this.transcriptStatus,
      analysisStatus: analysisStatus ?? this.analysisStatus,
      summary: summary ?? this.summary,
      keyPoints: keyPoints ?? this.keyPoints,
      openQuestions: openQuestions ?? this.openQuestions,
      analysisDraft: clearAnalysisDraft
          ? null
          : (analysisDraft ?? this.analysisDraft),
      minutesConfirmed: minutesConfirmed ?? this.minutesConfirmed,
      confirmedAt: confirmedAt ?? this.confirmedAt,
      confirmedBy: confirmedBy ?? this.confirmedBy,
      processingError: clearProcessingError
          ? null
          : (processingError ?? this.processingError),
      aiModel: aiModel ?? this.aiModel,
    );
  }
}
