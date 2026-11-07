import 'package:meeting_minutes_ai/models/action_item.dart';

/// Which part of a meeting matched the query.
enum SearchMatchField {
  title('Meeting title'),
  summary('Summary'),
  transcript('Transcript'),
  decision('Decision'),
  actionItem('Action item'),
  description('Description');

  const SearchMatchField(this.label);

  final String label;
}

/// A single search hit, always tied to a meeting the user may access.
class SearchResult {
  const SearchResult({
    required this.meetingId,
    required this.groupId,
    required this.groupName,
    required this.meetingTitle,
    required this.meetingDate,
    required this.excerpt,
    required this.score,
    required this.matchedFields,
    this.relatedActionItems = const <ActionItem>[],
    this.relatedDecisions = const <String>[],
  });

  final String meetingId;
  final String groupId;
  final String groupName;
  final String meetingTitle;
  final DateTime meetingDate;
  final String excerpt;
  final double score;
  final List<SearchMatchField> matchedFields;
  final List<ActionItem> relatedActionItems;
  final List<String> relatedDecisions;

  String get bestMatchLabel =>
      matchedFields.isEmpty ? 'Meeting' : matchedFields.first.label;
}
