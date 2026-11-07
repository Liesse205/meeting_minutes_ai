import 'package:meeting_minutes_ai/core/utils/map_readers.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';

/// How a transcript was produced.
enum TranscriptSource {
  recorded('Recording'),
  imported('Imported text');

  const TranscriptSource(this.label);

  final String label;

  static TranscriptSource fromDb(Object? value) =>
      readString(value).toLowerCase() == 'imported'
      ? TranscriptSource.imported
      : TranscriptSource.recorded;
}

/// A transcript document. The document id equals the meeting id, which makes
/// the relationship explicit and prevents orphan transcripts.
class Transcript {
  const Transcript({
    required this.meetingId,
    required this.groupId,
    required this.text,
    required this.createdAt,
    required this.updatedAt,
    this.status = ProcessingStatus.ready,
    this.source = TranscriptSource.recorded,
    this.language = 'en',
    this.durationSeconds = 0,
    this.audioStoragePath,
    this.audioUrl,
    this.error,
    this.aiModel,
    this.memberIds = const <String>[],
  });

  final String meetingId;
  final String groupId;
  final String text;
  final DateTime createdAt;
  final DateTime updatedAt;
  final ProcessingStatus status;
  final TranscriptSource source;
  final String language;
  final int durationSeconds;
  final String? audioStoragePath;
  final String? audioUrl;
  final String? error;
  final String? aiModel;

  /// Group members at write time (denormalised for access-scoped queries).
  final List<String> memberIds;

  bool get isEmpty => text.trim().isEmpty;

  int get wordCount => isEmpty ? 0 : text.trim().split(RegExp(r'\s+')).length;

  /// Rough reading time (200 wpm) used in the transcript screen.
  String get readingTimeLabel {
    final int minutes = (wordCount / 200).ceil();
    return minutes <= 1 ? '1 min read' : '$minutes min read';
  }

  factory Transcript.fromMap(String meetingId, Map<String, dynamic> map) =>
      Transcript(
        meetingId: readString(map['meetingId'], meetingId),
        groupId: readString(map['groupId']),
        text: readString(map['text']),
        createdAt: readDate(map['createdAt']) ?? DateTime.now(),
        updatedAt: readDate(map['updatedAt']) ?? DateTime.now(),
        status: ProcessingStatus.fromDb(map['status'] ?? 'ready'),
        source: TranscriptSource.fromDb(map['source']),
        language: readString(map['language'], 'en'),
        durationSeconds: readInt(map['durationSeconds']),
        audioStoragePath: readNullableString(map['audioStoragePath']),
        audioUrl: readNullableString(map['audioUrl']),
        error: readNullableString(map['error']),
        aiModel: readNullableString(map['aiModel']),
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'meetingId': meetingId,
    'groupId': groupId,
    'text': text,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'status': status.name,
    'source': source.name,
    'language': language,
    'durationSeconds': durationSeconds,
    'audioStoragePath': audioStoragePath,
    'audioUrl': audioUrl,
    'error': error,
    'aiModel': aiModel,
    'memberIds': memberIds,
  };

  Transcript copyWith({
    String? text,
    ProcessingStatus? status,
    String? error,
    String? audioStoragePath,
    String? audioUrl,
    String? aiModel,
    DateTime? updatedAt,
    List<String>? memberIds,
  }) {
    return Transcript(
      meetingId: meetingId,
      groupId: groupId,
      text: text ?? this.text,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      status: status ?? this.status,
      source: source,
      language: language,
      durationSeconds: durationSeconds,
      audioStoragePath: audioStoragePath ?? this.audioStoragePath,
      audioUrl: audioUrl ?? this.audioUrl,
      error: error,
      aiModel: aiModel ?? this.aiModel,
      memberIds: memberIds ?? this.memberIds,
    );
  }
}
