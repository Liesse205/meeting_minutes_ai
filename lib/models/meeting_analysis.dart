import 'package:meeting_minutes_ai/core/utils/map_readers.dart';
import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';

/// One action item proposed by the AI (before attendee review).
class AnalyzedActionItem {
  const AnalyzedActionItem({
    required this.description,
    this.ownerId,
    this.ownerName,
    this.dueDate,
    this.status = ActionStatus.open,
  });

  final String description;

  /// `null` means "unassigned" — the AI never invents an owner.
  final String? ownerId;
  final String? ownerName;

  /// `null` means "no deadline specified".
  final DateTime? dueDate;
  final ActionStatus status;

  bool get hasOwner => ownerId != null && ownerId!.isNotEmpty;

  bool get hasDeadline => dueDate != null;

  String get ownerLabel => hasOwner ? (ownerName ?? 'Assigned') : 'Unassigned';

  String get deadlineLabel =>
      hasDeadline ? dueDate!.toIso8601String().split('T').first : 'Unspecified';

  factory AnalyzedActionItem.fromMap(Map<String, dynamic> map) =>
      AnalyzedActionItem(
        description: readString(map['description']).trim(),
        ownerId: readNullableString(map['ownerId']),
        ownerName: readNullableString(map['ownerName']),
        dueDate: readDate(map['dueDate']),
        status: ActionStatus.fromDb(map['status']),
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'description': description,
    'ownerId': ownerId,
    'ownerName': ownerName,
    'dueDate': dueDate,
    'status': status.name,
  };

  AnalyzedActionItem copyWith({
    String? description,
    String? ownerId,
    String? ownerName,
    bool clearOwner = false,
    DateTime? dueDate,
    bool clearDueDate = false,
    ActionStatus? status,
  }) {
    return AnalyzedActionItem(
      description: description ?? this.description,
      ownerId: clearOwner ? null : (ownerId ?? this.ownerId),
      ownerName: clearOwner ? null : (ownerName ?? this.ownerName),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      status: status ?? this.status,
    );
  }
}

/// Structured result of the AI meeting analysis.
class MeetingAnalysis {
  const MeetingAnalysis({
    required this.summary,
    required this.keyPoints,
    required this.decisions,
    required this.actionItems,
    required this.openQuestions,
    required this.generatedAt,
    this.model,
    this.notice,
  });

  static const int maxActionItems = 40;
  static const int maxDecisions = 25;

  final String summary;
  final List<String> keyPoints;
  final List<String> decisions;
  final List<AnalyzedActionItem> actionItems;
  final List<String> openQuestions;
  final DateTime generatedAt;
  final String? model;

  /// Extra explanation shown to the user (e.g. "offline heuristic mode").
  final String? notice;

  bool get isEmpty =>
      summary.trim().isEmpty &&
      decisions.isEmpty &&
      actionItems.isEmpty &&
      keyPoints.isEmpty;

  /// Parses the JSON returned by the Cloud Function / Gemini.
  ///
  /// The parser is deliberately forgiving about key names (models sometimes
  /// return `task` instead of `description`) but strict about the two most
  /// important rules:
  ///  * an owner is only kept when it matches a real meeting participant;
  ///  * a deadline is only kept when it is a plausible, parseable date.
  factory MeetingAnalysis.fromAiJson(
    Map<String, dynamic> json, {
    required List<MeetingParticipant> participants,
    DateTime? meetingDate,
    String? model,
    String? notice,
  }) {
    final Map<String, dynamic> source = _unwrap(json);

    final String summary = _firstNonEmpty(<Object?>[
      source['summary'],
      source['meetingSummary'],
      source['overview'],
      source['minutes'],
    ]);

    final List<String> keyPoints = _dedupe(<String>[
      ...readStringList(source['keyPoints']),
      ...readStringList(source['key_points']),
      ...readStringList(source['discussionPoints']),
      ...readStringList(source['importantPoints']),
    ]).take(10).toList();

    final List<String> decisions = _dedupe(<String>[
      ...readStringList(source['decisions']),
      ...readStringList(source['decisionsMade']),
      ...readStringList(source['confirmedDecisions']),
      ..._decisionTexts(source['decisions']),
    ]).where((String d) => d.length > 3).take(maxDecisions).toList();

    final List<String> openQuestions = _dedupe(<String>[
      ...readStringList(source['openQuestions']),
      ...readStringList(source['unresolvedQuestions']),
      ...readStringList(source['questions']),
    ]).take(10).toList();

    final List<AnalyzedActionItem> actions = <AnalyzedActionItem>[];
    final List<Map<String, dynamic>> rawActions = <Map<String, dynamic>>[
      ...readMapList(source['actionItems']),
      ...readMapList(source['actions']),
      ...readMapList(source['tasks']),
    ];
    for (final Map<String, dynamic> raw in rawActions) {
      final String description = _firstNonEmpty(<Object?>[
        raw['description'],
        raw['task'],
        raw['action'],
        raw['title'],
        raw['text'],
      ]).trim();
      if (description.length < 4) continue;
      if (actions.any(
        (AnalyzedActionItem existing) =>
            existing.description.toLowerCase() == description.toLowerCase(),
      )) {
        continue;
      }

      final String? rawOwner = readNullableString(
        raw['owner'] ??
            raw['ownerName'] ??
            raw['assignee'] ??
            raw['responsible'],
      );
      final MeetingParticipant? resolvedOwner = _resolveOwner(
        rawOwner,
        participants,
      );
      final DateTime? due = _sanitiseDueDate(
        readDate(raw['deadline'] ?? raw['dueDate'] ?? raw['due']),
        meetingDate,
      );

      actions.add(
        AnalyzedActionItem(
          description: description,
          ownerId: resolvedOwner?.userId,
          ownerName: resolvedOwner?.name,
          dueDate: due,
          status: ActionStatus.fromDb(raw['status']),
        ),
      );
      if (actions.length >= maxActionItems) break;
    }

    return MeetingAnalysis(
      summary: summary,
      keyPoints: keyPoints,
      decisions: decisions,
      actionItems: actions,
      openQuestions: openQuestions,
      generatedAt: DateTime.now(),
      model: model ?? readNullableString(source['model']),
      notice: notice,
    );
  }

  /// Serialises the draft so it can be stored on the meeting document.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'summary': summary,
    'keyPoints': keyPoints,
    'decisions': decisions,
    'actionItems': actionItems
        .map((AnalyzedActionItem a) => a.toMap())
        .toList(),
    'openQuestions': openQuestions,
    'generatedAt': generatedAt,
    'model': model,
    'notice': notice,
  };

  factory MeetingAnalysis.fromMap(Map<String, dynamic> map) => MeetingAnalysis(
    summary: readString(map['summary']),
    keyPoints: readStringList(map['keyPoints']),
    decisions: readStringList(map['decisions']),
    actionItems: readMapList(map['actionItems'])
        .map(AnalyzedActionItem.fromMap)
        .toList(),
    openQuestions: readStringList(map['openQuestions']),
    generatedAt: readDate(map['generatedAt']) ?? DateTime.now(),
    model: readNullableString(map['model']),
    notice: readNullableString(map['notice']),
  );

  MeetingAnalysis copyWith({
    String? summary,
    List<String>? keyPoints,
    List<String>? decisions,
    List<AnalyzedActionItem>? actionItems,
    List<String>? openQuestions,
  }) {
    return MeetingAnalysis(
      summary: summary ?? this.summary,
      keyPoints: keyPoints ?? this.keyPoints,
      decisions: decisions ?? this.decisions,
      actionItems: actionItems ?? this.actionItems,
      openQuestions: openQuestions ?? this.openQuestions,
      generatedAt: generatedAt,
      model: model,
      notice: notice,
    );
  }

  // ------------------------------------------------------------------ helpers

  /// Some models wrap the payload in `{ "meeting": {...} }` or similar.
  static Map<String, dynamic> _unwrap(Map<String, dynamic> json) {
    for (final String key in <String>[
      'meeting',
      'result',
      'data',
      'minutes',
      'analysis',
    ]) {
      final Object? value = json[key];
      if (value is Map && value.length > 1) {
        return value.map((Object? k, Object? v) => MapEntry(k.toString(), v));
      }
    }
    return json;
  }

  static String _firstNonEmpty(List<Object?> candidates) {
    for (final Object? candidate in candidates) {
      final String text = readString(candidate).trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  static List<String> _decisionTexts(Object? value) {
    if (value is! List) return const <String>[];
    return value
        .whereType<Map>()
        .map(
          (Map item) => readString(
            item['text'] ?? item['decision'] ?? item['description'],
          ).trim(),
        )
        .where((String text) => text.isNotEmpty)
        .toList();
  }

  static List<String> _dedupe(List<String> values) {
    final List<String> result = <String>[];
    final Set<String> seen = <String>{};
    for (final String value in values) {
      final String cleaned = value.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (cleaned.isEmpty) continue;
      final String key = cleaned.toLowerCase();
      if (seen.add(key)) result.add(cleaned);
    }
    return result;
  }

  /// A name is only accepted when it identifies one participant. "john" matches
  /// "John Smith" only if no other participant is called John.
  static MeetingParticipant? _resolveOwner(
    String? rawName,
    List<MeetingParticipant> participants,
  ) {
    if (rawName == null) return null;
    final String name = rawName.trim().toLowerCase();
    if (name.isEmpty ||
        name == 'unassigned' ||
        name == 'none' ||
        name == 'tbd' ||
        name == 'n/a' ||
        name == 'unspecified') {
      return null;
    }

    final List<MeetingParticipant> exact = participants
        .where((MeetingParticipant p) => p.name.trim().toLowerCase() == name)
        .toList();
    if (exact.length == 1) return exact.first;

    final List<MeetingParticipant> firstNameMatches = participants.where((
      MeetingParticipant p,
    ) {
      final List<String> parts = p.name.trim().toLowerCase().split(
        RegExp(r'\s+'),
      );
      return parts.isNotEmpty && parts.first == name;
    }).toList();
    if (firstNameMatches.length == 1) return firstNameMatches.first;

    return null;
  }

  static DateTime? _sanitiseDueDate(DateTime? value, DateTime? meetingDate) {
    if (value == null) return null;
    final DateTime due = DateTime(value.year, value.month, value.day);
    final DateTime reference = meetingDate ?? DateTime.now();
    if (due.year < 2000 || due.year > reference.year + 5) return null;
    // Reject hallucinated deadlines far in the past relative to the meeting.
    if (due.isBefore(
      DateTime(reference.year - 1, reference.month, reference.day),
    )) {
      return null;
    }
    return due;
  }
}
