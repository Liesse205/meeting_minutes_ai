import 'package:meeting_minutes_ai/core/utils/map_readers.dart';

/// A decision recorded during a meeting (`decisions/{decisionId}`).
///
/// `confirmed` distinguishes an AI *proposal* from a decision the attendees
/// approved. Only confirmed decisions are treated as final minutes.
class Decision {
  const Decision({
    required this.id,
    required this.meetingId,
    required this.groupId,
    required this.text,
    required this.createdAt,
    this.confirmed = false,
    this.confirmedAt,
    this.createdBy,
    this.memberIds = const <String>[],
  });

  final String id;
  final String meetingId;
  final String groupId;
  final String text;
  final bool confirmed;
  final DateTime createdAt;
  final DateTime? confirmedAt;
  final String? createdBy;

  /// Group members at write time (denormalised for access-scoped queries).
  final List<String> memberIds;

  factory Decision.fromMap(String id, Map<String, dynamic> map) => Decision(
    id: readString(map['id'], id),
    meetingId: readString(map['meetingId']),
    groupId: readString(map['groupId']),
    text: readString(map['text']),
    confirmed: readBool(map['confirmed']),
    createdAt: readDate(map['createdAt']) ?? DateTime.now(),
    confirmedAt: readDate(map['confirmedAt']),
    createdBy: readNullableString(map['createdBy']),
  );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'meetingId': meetingId,
    'groupId': groupId,
    'text': text,
    'confirmed': confirmed,
    'createdAt': createdAt,
    'confirmedAt': confirmedAt,
    'createdBy': createdBy,
    'memberIds': memberIds,
  };
}
