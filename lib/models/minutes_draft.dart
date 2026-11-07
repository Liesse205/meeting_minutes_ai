import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/meeting_analysis.dart';

/// A single editable action item inside the review screen.
class ActionItemDraft {
  ActionItemDraft({
    required this.description,
    this.ownerId,
    this.ownerName,
    this.dueDate,
    this.status = ActionStatus.open,
    this.fromAi = false,
  });

  String description;
  String? ownerId;
  String? ownerName;
  DateTime? dueDate;
  ActionStatus status;

  /// True when the item came from the AI (shown with an "AI" badge).
  final bool fromAi;

  bool get isUnassigned => ownerId == null || ownerId!.isEmpty;

  String get ownerLabel =>
      isUnassigned ? 'Unassigned' : (ownerName ?? 'Assigned');

  factory ActionItemDraft.fromAnalyzed(AnalyzedActionItem item) =>
      ActionItemDraft(
        description: item.description,
        ownerId: item.ownerId,
        ownerName: item.ownerName,
        dueDate: item.dueDate,
        status: item.status,
        fromAi: true,
      );

  AnalyzedActionItem toAnalyzed() => AnalyzedActionItem(
    description: description,
    ownerId: ownerId,
    ownerName: ownerName,
    dueDate: dueDate,
    status: status,
  );

  ActionItemDraft copyWith({
    String? description,
    String? ownerId,
    String? ownerName,
    DateTime? dueDate,
    ActionStatus? status,
  }) => ActionItemDraft(
    description: description ?? this.description,
    ownerId: ownerId ?? this.ownerId,
    ownerName: ownerName ?? this.ownerName,
    dueDate: dueDate ?? this.dueDate,
    status: status ?? this.status,
    fromAi: fromAi,
  );
}

/// The complete, attendee-editable set of minutes before they are committed to
/// Firestore. Editing happens on this object; nothing is saved until the
/// attendee presses "Confirm minutes".
class MinutesDraft {
  MinutesDraft({
    required this.summary,
    required this.keyPoints,
    required this.decisions,
    required this.actionItems,
    required this.openQuestions,
    this.notice,
  });

  String summary;
  List<String> keyPoints;
  List<String> decisions;
  List<ActionItemDraft> actionItems;
  List<String> openQuestions;
  final String? notice;

  factory MinutesDraft.fromAnalysis(MeetingAnalysis analysis) => MinutesDraft(
    summary: analysis.summary,
    keyPoints: <String>[...analysis.keyPoints],
    decisions: <String>[...analysis.decisions],
    actionItems: analysis.actionItems
        .map(ActionItemDraft.fromAnalyzed)
        .toList(),
    openQuestions: <String>[...analysis.openQuestions],
    notice: analysis.notice,
  );

  MeetingAnalysis toAnalysis({String? model}) => MeetingAnalysis(
    summary: summary.trim(),
    keyPoints: keyPoints.where((String s) => s.trim().isNotEmpty).toList(),
    decisions: decisions.where((String s) => s.trim().isNotEmpty).toList(),
    actionItems: actionItems
        .where((ActionItemDraft a) => a.description.trim().isNotEmpty)
        .map((ActionItemDraft a) => a.toAnalyzed())
        .toList(),
    openQuestions: openQuestions
        .where((String s) => s.trim().isNotEmpty)
        .toList(),
    generatedAt: DateTime.now(),
    model: model,
    notice: notice,
  );

  /// Validates before confirmation. Returns a user-facing message or `null`.
  String? validate() {
    if (summary.trim().length < 10) {
      return 'Add a short summary before confirming the minutes.';
    }
    if (decisions.isEmpty && actionItems.isEmpty) {
      return 'Confirm at least one decision or action item.';
    }
    if (actionItems.any(
      (ActionItemDraft a) => a.description.trim().length < 4,
    )) {
      return 'Every action item needs a description.';
    }
    return null;
  }

  int get unassignedCount =>
      actionItems.where((ActionItemDraft a) => a.isUnassigned).length;

  int get missingDeadlineCount =>
      actionItems.where((ActionItemDraft a) => a.dueDate == null).length;
}
