import 'dart:io';

import '../../core/errors/app_exception.dart';
import '../../core/utils/text_helpers.dart';
import '../../models/action_item.dart';
import '../../models/meeting.dart';
import '../../models/meeting_analysis.dart';
import 'meeting_ai_service.dart';

/// Rule-based meeting analysis that runs on the device.
///
/// This is the fallback used when Gemini / Cloud Functions are not configured.
/// It reads the **actual transcript** and extracts decisions, action items,
/// owners and deadlines with deterministic rules — it is not a canned sample.
/// Owners are only taken from a speaker prefix or an explicit participant name,
/// and deadlines only from recognisable date expressions, so the "never invent"
/// rules still hold.
class LocalHeuristicAiService implements MeetingAiService {
  const LocalHeuristicAiService();

  static const String notice =
      'Generated on device with rule-based analysis (Gemini is not configured). '
      'Review every summary, decision and action item before confirming.';

  @override
  bool get isAvailable => true;

  @override
  bool get canTranscribe => false;

  @override
  String get providerLabel => 'On-device analysis';

  @override
  String? get unavailabilityReason =>
      'Turning recorded audio into text needs the Gemini Cloud Function. You can '
      'paste or type the transcript instead, then run the analysis.';

  @override
  Future<String> transcribeAudio({
    required String meetingId,
    required String storagePath,
    File? localFile,
    void Function(String stage)? onStage,
  }) async {
    throw const FeatureUnavailableException(
      'Speech-to-text is provided by the Gemini Cloud Function. Deploy the '
      'functions and set GEMINI_API_KEY to transcribe recordings, or paste the '
      'transcript manually from the meeting screen.',
      code: 'transcription-unavailable',
    );
  }

  @override
  Future<MeetingAnalysis> analyzeTranscript({
    required String transcript,
    required List<MeetingParticipant> participants,
    required DateTime meetingDate,
    String? meetingTitle,
  }) async {
    final List<_Sentence> sentences = _split(transcript);
    final List<String> decisions = <String>[];
    final List<String> keyPoints = <String>[];
    final List<String> questions = <String>[];
    final List<AnalyzedActionItem> actions = <AnalyzedActionItem>[];
    final Set<String> actionKeys = <String>{};

    for (final _Sentence sentence in sentences) {
      final String text = sentence.text.trim();
      if (text.length < 8) continue;
      final String lower = text.toLowerCase();

      final bool isQuestion = text.endsWith('?');
      final bool hasDecisionCue = _decisionCues.any(
        (String cue) => lower.contains(cue),
      );
      final bool hasActionCue = _actionCues.any(
        (String cue) => lower.contains(cue),
      );
      final bool hasDiscussionCue = _discussionCues.any(
        (String cue) => lower.contains(cue),
      );

      if (isQuestion && questions.length < 6) {
        questions.add(_cleanQuestion(text));
        continue;
      }

      if (hasDecisionCue && !isQuestion) {
        final String decision = _cleanDecision(text);
        if (decision.length > 5 &&
            !decisions.any(
              (String d) => d.toLowerCase() == decision.toLowerCase(),
            )) {
          if (decisions.length < 10) decisions.add(decision);
        }
        // A decision may also create work, e.g. "We decided Maria will own the budget".
        if (!hasActionCue) continue;
      }

      if (hasActionCue) {
        final AnalyzedActionItem? action = _buildAction(
          sentence,
          participants,
          meetingDate,
        );
        if (action != null) {
          final String key = action.description.toLowerCase();
          if (actionKeys.add(key) && actions.length < 15) actions.add(action);
        }
      }

      if (hasDiscussionCue && keyPoints.length < 6) {
        final String point = _truncate(_stripSpeaker(text), 160);
        if (point.length > 10) keyPoints.add(point);
      }
    }

    // If nobody used explicit cues, fall back to the most informative sentences
    // so the user still gets a usable starting point.
    if (keyPoints.isEmpty) {
      for (final _Sentence sentence in sentences.take(6)) {
        if (sentence.text.length > 25) {
          keyPoints.add(_truncate(_stripSpeaker(sentence.text), 160));
        }
        if (keyPoints.length >= 3) break;
      }
    }

    final String summary = _buildSummary(keyPoints, decisions, actions);

    return MeetingAnalysis(
      summary: summary,
      keyPoints: keyPoints,
      decisions: decisions,
      actionItems: actions,
      openQuestions: questions,
      generatedAt: DateTime.now(),
      model: 'local-heuristic',
      notice: notice,
    );
  }

  @override
  Future<AiSearchAnswer?> semanticSearch({
    required String query,
    required String context,
  }) async => null;

  // ------------------------------------------------------------------ parsing

  static const List<String> _decisionCues = <String>[
    'we decided',
    'decided to',
    'decision was',
    'we agreed',
    'agreed to',
    'approved',
    'we will go with',
    'we chose',
    'final decision',
    'napagkasunduan',
    'conclusion:',
    'it was decided',
  ];

  static const List<String> _actionCues = <String>[
    'action item',
    'action:',
    'task:',
    'will ',
    'to-do',
    'need to',
    'needs to',
    'should ',
    'assign',
    'follow up',
    'follow-up',
    'responsible for',
    'prepare ',
    'send ',
    'complete ',
    'review ',
    'draft ',
    'schedule ',
    'take care of',
    'provide ',
    'finalise',
    'finalize',
  ];

  static const List<String> _discussionCues = <String>[
    'discussed',
    'noted',
    'raised',
    'concern',
    'update on',
    'reviewed',
    'reported',
    'explained',
    'mentioned',
    'talked about',
  ];

  List<_Sentence> _split(String transcript) {
    final List<_Sentence> result = <_Sentence>[];
    for (final String rawLine in transcript.split(RegExp(r'[\n\r]+'))) {
      final String line = rawLine.trim();
      if (line.isEmpty) continue;
      String? speaker;
      String content = line;
      final RegExpMatch? match = RegExp(
        r"^([A-Z][A-Za-z .'-]{1,38})\s*:\s*(.+)$",
      ).firstMatch(line);
      if (match != null) {
        speaker = match.group(1)!.trim();
        content = match.group(2)!.trim();
      }
      // Split long lines into sentences, preserving the speaker.
      for (final String part in content.split(RegExp(r'(?<=[.!?])\s+'))) {
        final String sentence = part.trim();
        if (sentence.isEmpty) continue;
        result.add(_Sentence(sentence, speaker));
      }
    }
    return result;
  }

  AnalyzedActionItem? _buildAction(
    _Sentence sentence,
    List<MeetingParticipant> participants,
    DateTime meetingDate,
  ) {
    final String text = sentence.text.trim();
    final String description = _cleanActionText(text);

    // "Action item: prepare the budget" with no verb is still a task.
    if (description.length < 6) return null;

    final MeetingParticipant? owner = _resolveOwner(
      sentence,
      text,
      participants,
    );
    final DateTime? due = _findDeadline(text, meetingDate);
    final String lower = text.toLowerCase();
    final ActionStatus status =
        (lower.contains('completed') || lower.contains('already done'))
        ? ActionStatus.done
        : (lower.contains('in progress') || lower.contains('ongoing'))
        ? ActionStatus.inProgress
        : ActionStatus.open;

    return AnalyzedActionItem(
      description: description,
      ownerId: owner?.userId,
      ownerName: owner?.name,
      dueDate: due,
      status: status,
    );
  }

  MeetingParticipant? _resolveOwner(
    _Sentence sentence,
    String text,
    List<MeetingParticipant> participants,
  ) {
    final String? speaker = sentence.speaker;
    if (speaker != null) {
      final MeetingParticipant? speakerMatch = _findParticipant(
        speaker,
        participants,
      );
      if (speakerMatch != null) return speakerMatch;
    }

    // Explicit "assign to X" / "X will ..." inside the sentence.
    final List<MeetingParticipant> mentioned = participants
        .where((MeetingParticipant p) => _mentions(text, p.name))
        .toList();
    if (mentioned.length == 1) return mentioned.single;
    return null;
  }

  MeetingParticipant? _findParticipant(
    String name,
    List<MeetingParticipant> participants,
  ) {
    final String needle = name.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final MeetingParticipant p in participants) {
      if (p.name.trim().toLowerCase() == needle) return p;
    }
    final List<MeetingParticipant> firstNames = participants.where((
      MeetingParticipant p,
    ) {
      final List<String> parts = p.name.trim().toLowerCase().split(
        RegExp(r'\s+'),
      );
      return parts.isNotEmpty && parts.first == needle;
    }).toList();
    if (firstNames.length == 1) return firstNames.single;
    for (final MeetingParticipant p in participants) {
      if (p.name.toLowerCase().contains(needle) && needle.length > 3) return p;
    }
    return null;
  }

  bool _mentions(String text, String name) {
    final String trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final List<String> candidates = <String>{
      trimmed,
      trimmed.split(RegExp(r'\s+')).first,
    }.where((String c) => c.length > 2).toList();
    for (final String candidate in candidates) {
      final RegExp pattern = RegExp(
        '(?<![A-Za-z])${RegExp.escape(candidate)}(?![A-Za-z])',
        caseSensitive: false,
      );
      if (pattern.hasMatch(text)) return true;
    }
    return false;
  }

  DateTime? _findDeadline(String text, DateTime meetingDate) {
    final String lower = text.toLowerCase();

    final RegExp iso = RegExp(r'(\d{4})-(\d{1,2})-(\d{1,2})');
    final RegExpMatch? isoMatch = iso.firstMatch(lower);
    if (isoMatch != null) {
      return DateTime(
        int.parse(isoMatch.group(1)!),
        int.parse(isoMatch.group(2)!),
        int.parse(isoMatch.group(3)!),
      );
    }

    final RegExp slash = RegExp(r'\b(\d{1,2})/(\d{1,2})/(\d{4})\b');
    final RegExpMatch? slashMatch = slash.firstMatch(lower);
    if (slashMatch != null) {
      return DateTime(
        int.parse(slashMatch.group(3)!),
        int.parse(slashMatch.group(1)!),
        int.parse(slashMatch.group(2)!),
      );
    }

    if (lower.contains('today')) {
      return DateTime(meetingDate.year, meetingDate.month, meetingDate.day);
    }
    if (lower.contains('tomorrow')) {
      return DateTime(
        meetingDate.year,
        meetingDate.month,
        meetingDate.day,
      ).add(const Duration(days: 1));
    }
    if (lower.contains('end of week') || lower.contains('by friday')) {
      final int daysUntilFriday = (DateTime.friday - meetingDate.weekday) % 7;
      return DateTime(
        meetingDate.year,
        meetingDate.month,
        meetingDate.day,
      ).add(Duration(days: daysUntilFriday == 0 ? 7 : daysUntilFriday));
    }
    if (lower.contains('next week') || lower.contains('end of next week')) {
      final int daysUntilMonday =
          (DateTime.monday - meetingDate.weekday + 7) % 7;
      return DateTime(
        meetingDate.year,
        meetingDate.month,
        meetingDate.day,
      ).add(Duration(days: daysUntilMonday == 0 ? 7 : daysUntilMonday));
    }
    if (lower.contains('next month')) {
      final DateTime next = DateTime(
        meetingDate.year,
        meetingDate.month + 1,
        1,
      );
      return DateTime(next.year, next.month, 1);
    }
    if (lower.contains('end of month')) {
      return DateTime(meetingDate.year, meetingDate.month + 1, 0);
    }

    final RegExp inDays = RegExp(r'in (\d{1,2}) (day|days|week|weeks)');
    final RegExpMatch? inDaysMatch = inDays.firstMatch(lower);
    if (inDaysMatch != null) {
      final int amount = int.parse(inDaysMatch.group(1)!);
      final bool weeks = inDaysMatch.group(2)!.startsWith('week');
      return DateTime(
        meetingDate.year,
        meetingDate.month,
        meetingDate.day,
      ).add(Duration(days: weeks ? amount * 7 : amount));
    }

    final RegExp weekday = RegExp(
      r'\b(?:by|before|on|due)\s+(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b',
    );
    final RegExpMatch? weekdayMatch = weekday.firstMatch(lower);
    if (weekdayMatch != null) {
      final int target = _weekdayNumber(weekdayMatch.group(1)!);
      int delta = (target - meetingDate.weekday) % 7;
      if (delta <= 0) delta += 7;
      return DateTime(
        meetingDate.year,
        meetingDate.month,
        meetingDate.day,
      ).add(Duration(days: delta));
    }

    final RegExp monthDay = RegExp(
      r'\b(?:by|before|on|due)\s+(january|february|march|april|may|june|july|august|september|october|november|december)\s+(\d{1,2})\b',
    );
    final RegExpMatch? monthDayMatch = monthDay.firstMatch(lower);
    if (monthDayMatch != null) {
      final int month = _monthNumber(monthDayMatch.group(1)!);
      final int day = int.parse(monthDayMatch.group(2)!);
      DateTime candidate = DateTime(meetingDate.year, month, day);
      if (candidate.isBefore(
        DateTime(meetingDate.year, meetingDate.month, meetingDate.day),
      )) {
        candidate = DateTime(meetingDate.year + 1, month, day);
      }
      return candidate;
    }

    // An unrecognised "by ..." expression is treated as unspecified rather than
    // guessed — the AI must never invent a deadline.
    return null;
  }

  int _weekdayNumber(String name) {
    const Map<String, int> days = <String, int>{
      'monday': DateTime.monday,
      'tuesday': DateTime.tuesday,
      'wednesday': DateTime.wednesday,
      'thursday': DateTime.thursday,
      'friday': DateTime.friday,
      'saturday': DateTime.saturday,
      'sunday': DateTime.sunday,
    };
    return days[name] ?? DateTime.monday;
  }

  int _monthNumber(String name) {
    const List<String> months = <String>[
      'january',
      'february',
      'march',
      'april',
      'may',
      'june',
      'july',
      'august',
      'september',
      'october',
      'november',
      'december',
    ];
    final int index = months.indexOf(name);
    return index < 0 ? 1 : index + 1;
  }

  // ----------------------------------------------------------------- cleaning

  String _stripSpeaker(String text) {
    final RegExpMatch? match = RegExp(r"^([A-Z][A-Za-z .'-]{1,38})\s*:\s*(.+)$")
        .firstMatch(text.trim());
    return match?.group(2)?.trim() ?? text.trim();
  }

  String _cleanActionText(String text) {
    String cleaned = _stripSpeaker(text);
    cleaned = cleaned.replaceFirst(
      RegExp(
        r'^(action item|action|task|to-?do|next step)s?\s*[:\-]\s*',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceFirst(RegExp(r'^[-*•]\s*'), '');
    cleaned = _truncate(cleaned.trim(), 220);
    if (cleaned.isEmpty) return cleaned;
    return TextHelpers.capitalise(cleaned);
  }

  String _cleanDecision(String text) {
    String cleaned = _stripSpeaker(text);
    cleaned = cleaned.replaceFirst(
      RegExp(
        r'^(decision|decided|conclusion)\s*[:\-]\s*',
        caseSensitive: false,
      ),
      '',
    );
    return TextHelpers.capitalise(_truncate(cleaned.trim(), 220));
  }

  String _cleanQuestion(String text) => _truncate(_stripSpeaker(text), 180);

  String _buildSummary(
    List<String> keyPoints,
    List<String> decisions,
    List<AnalyzedActionItem> actions,
  ) {
    final StringBuffer buffer = StringBuffer();
    if (keyPoints.isNotEmpty) {
      buffer.write(
        'The team discussed ${keyPoints.take(2).map(_lowerFirst).join(' and ')}.',
      );
    }
    if (decisions.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(
        '${decisions.length == 1 ? 'One decision was' : '${decisions.length} decisions were'} recorded.',
      );
    }
    if (actions.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(
        '${actions.length == 1 ? 'One action item was' : '${actions.length} action items were'} identified'
        '${actions.where((AnalyzedActionItem a) => a.hasOwner).isEmpty ? '' : ', with confirmed owners where stated'}.',
      );
    }
    if (buffer.isEmpty) {
      return 'No clear decisions or action items were detected in this transcript. '
          'Review the transcript and add them manually.';
    }
    return buffer.toString();
  }

  String _lowerFirst(String value) {
    if (value.isEmpty) return value;
    return value[0].toLowerCase() + value.substring(1);
  }

  String _truncate(String value, int max) {
    final String cleaned = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length <= max) return cleaned;
    return '${cleaned.substring(0, max - 1).trimRight()}…';
  }
}

class _Sentence {
  const _Sentence(this.text, this.speaker);

  final String text;
  final String? speaker;
}
