import '../core/utils/date_helpers.dart';
import '../core/utils/text_helpers.dart';
import '../models/action_item.dart';
import '../models/decision.dart';
import '../models/meeting.dart';
import '../models/search_result.dart';
import '../models/transcript.dart';
import 'data/app_data_store.dart';
import 'data/collections.dart';
import 'data/store_query.dart';

/// Keyword search across the meeting knowledge base.
///
/// Only documents whose `memberIds` contain the caller are fetched, so results
/// can never leak another group's information. Gemini-assisted answers are an
/// optional layer on top (see `SearchProvider`).
class SearchService {
  SearchService(this._store);

  final AppDataStore _store;

  static const Map<SearchMatchField, double> _weights =
      <SearchMatchField, double>{
        SearchMatchField.title: 6,
        SearchMatchField.decision: 5,
        SearchMatchField.summary: 4,
        SearchMatchField.actionItem: 3,
        SearchMatchField.description: 2,
        SearchMatchField.transcript: 1.5,
      };

  Future<List<SearchResult>> search({
    required String query,
    required String uid,
    int limit = 25,
  }) async {
    final List<String> keywords = TextHelpers.keywords(query);
    if (keywords.isEmpty) return const <SearchResult>[];

    final List<StoreDocument> meetingDocs = await _store.getQuery(
      StoreQuery(Db.meetings)
          .where('memberIds', StoreFilterOp.arrayContains, uid)
          .take(150),
    );
    final List<StoreDocument> decisionDocs = await _store.getQuery(
      StoreQuery(Db.decisions)
          .where('memberIds', StoreFilterOp.arrayContains, uid)
          .take(300),
    );
    final List<StoreDocument> actionDocs = await _store.getQuery(
      StoreQuery(Db.actionItems)
          .where('memberIds', StoreFilterOp.arrayContains, uid)
          .take(400),
    );
    final List<StoreDocument> transcriptDocs = await _store.getQuery(
      StoreQuery(Db.transcripts)
          .where('memberIds', StoreFilterOp.arrayContains, uid)
          .take(80),
    );

    final Map<String, List<Decision>> decisionsByMeeting =
        <String, List<Decision>>{};
    for (final StoreDocument doc in decisionDocs) {
      final Decision decision = Decision.fromMap(doc.id, doc.data);
      decisionsByMeeting
          .putIfAbsent(decision.meetingId, () => <Decision>[])
          .add(decision);
    }
    final Map<String, List<ActionItem>> actionsByMeeting =
        <String, List<ActionItem>>{};
    for (final StoreDocument doc in actionDocs) {
      final ActionItem item = ActionItem.fromMap(doc.id, doc.data);
      actionsByMeeting
          .putIfAbsent(item.meetingId, () => <ActionItem>[])
          .add(item);
    }
    final Map<String, Transcript> transcriptsByMeeting = <String, Transcript>{};
    for (final StoreDocument doc in transcriptDocs) {
      transcriptsByMeeting[doc.id] = Transcript.fromMap(doc.id, doc.data);
    }

    final List<SearchResult> results = <SearchResult>[];
    for (final StoreDocument doc in meetingDocs) {
      final Meeting meeting = Meeting.fromMap(doc.id, doc.data);
      final SearchResult? result = _scoreMeeting(
        meeting: meeting,
        decisions: decisionsByMeeting[meeting.id] ?? const <Decision>[],
        actions: actionsByMeeting[meeting.id] ?? const <ActionItem>[],
        transcript: transcriptsByMeeting[meeting.id],
        keywords: keywords,
      );
      if (result != null) results.add(result);
    }

    results.sort(
      (SearchResult a, SearchResult b) => b.score.compareTo(a.score),
    );
    return results.take(limit).toList();
  }

  SearchResult? _scoreMeeting({
    required Meeting meeting,
    required List<Decision> decisions,
    required List<ActionItem> actions,
    required Transcript? transcript,
    required List<String> keywords,
  }) {
    double total = 0;
    final Map<SearchMatchField, double> fieldScores =
        <SearchMatchField, double>{};
    String bestText = '';
    double bestFieldScore = 0;

    void consider(SearchMatchField field, String text) {
      if (text.trim().isEmpty) return;
      final double occurrences = _countMatches(text, keywords);
      if (occurrences <= 0) return;
      final double score = _weights[field]! * occurrences;
      fieldScores[field] = (fieldScores[field] ?? 0) + score;
      total += score;
      if (score > bestFieldScore) {
        bestFieldScore = score;
        bestText = text;
      }
    }

    consider(SearchMatchField.title, meeting.title);
    consider(SearchMatchField.description, meeting.description);
    consider(SearchMatchField.summary, meeting.summary);
    for (final String point in meeting.keyPoints) {
      consider(SearchMatchField.summary, point);
    }
    final List<Decision> matchedDecisions = <Decision>[];
    for (final Decision decision in decisions) {
      final double before = fieldScores[SearchMatchField.decision] ?? 0;
      consider(SearchMatchField.decision, decision.text);
      if ((fieldScores[SearchMatchField.decision] ?? 0) > before) {
        matchedDecisions.add(decision);
      }
    }
    final List<ActionItem> matchedActions = <ActionItem>[];
    for (final ActionItem item in actions) {
      final double before = fieldScores[SearchMatchField.actionItem] ?? 0;
      consider(SearchMatchField.actionItem, item.description);
      if ((fieldScores[SearchMatchField.actionItem] ?? 0) > before) {
        matchedActions.add(item);
      }
    }
    if (transcript != null && transcript.text.isNotEmpty) {
      consider(SearchMatchField.transcript, transcript.text);
    }

    if (total <= 0) return null;

    final List<SearchMatchField> ordered = fieldScores.keys.toList()
      ..sort(
        (SearchMatchField a, SearchMatchField b) =>
            (fieldScores[b] ?? 0).compareTo(fieldScores[a] ?? 0),
      );

    return SearchResult(
      meetingId: meeting.id,
      groupId: meeting.groupId,
      groupName: meeting.groupName,
      meetingTitle: meeting.title,
      meetingDate: meeting.scheduledAt,
      excerpt: _excerpt(bestText, keywords),
      score: total,
      matchedFields: ordered,
      relatedActionItems: matchedActions.isEmpty
          ? actions.take(3).toList()
          : matchedActions.take(4).toList(),
      relatedDecisions: matchedDecisions.isEmpty
          ? decisions.take(2).map((Decision d) => d.text).toList()
          : matchedDecisions.take(3).map((Decision d) => d.text).toList(),
    );
  }

  double _countMatches(String text, List<String> keywords) {
    final String lower = text.toLowerCase();
    double score = 0;
    for (final String keyword in keywords) {
      int index = lower.indexOf(keyword);
      int hits = 0;
      while (index != -1 && hits < 4) {
        hits++;
        index = lower.indexOf(keyword, index + keyword.length);
      }
      score += hits;
    }
    return score;
  }

  String _excerpt(String text, List<String> keywords) {
    final String collapsed = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return '';
    final String lower = collapsed.toLowerCase();
    int index = -1;
    for (final String keyword in keywords) {
      index = lower.indexOf(keyword);
      if (index != -1) break;
    }
    if (index == -1) return TextHelpers.truncate(collapsed, 160);
    final int start = (index - 70).clamp(0, collapsed.length);
    final int end = (index + 120).clamp(0, collapsed.length);
    return '${start > 0 ? '…' : ''}${collapsed.substring(start, end).trim()}'
        '${end < collapsed.length ? '…' : ''}';
  }

  /// Compact context for the optional Gemini answer.
  String buildAiContext(List<SearchResult> results) {
    final StringBuffer buffer = StringBuffer();
    for (final SearchResult result in results.take(8)) {
      buffer.writeln(
        'Meeting: ${result.meetingTitle} (${AppDate.dayMonthYear(result.meetingDate)})',
      );
      buffer.writeln('Group: ${result.groupName}');
      for (final String decision in result.relatedDecisions) {
        buffer.writeln('Decision: $decision');
      }
      for (final ActionItem item in result.relatedActionItems) {
        buffer.writeln(
          'Action: ${item.description} — owner ${item.ownerLabel}, ${AppDate.dueLabel(item.dueDate)}',
        );
      }
      buffer.writeln('Excerpt: ${result.excerpt}');
      buffer.writeln('---');
    }
    return buffer.toString();
  }
}
