import 'package:meeting_minutes_ai/core/utils/date_helpers.dart';
import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';

/// Aggregates already-loaded Firestore records into dashboard numbers.
///
/// Everything is derived from real records — nothing here is hard-coded — and
/// keeping it in a pure class makes it unit-testable.
class DashboardStats {
  const DashboardStats({
    required this.meetingCount,
    required this.upcomingMeetings,
    required this.recentMeetings,
    required this.myOpenCount,
    required this.myInProgressCount,
    required this.myCompletedCount,
    required this.myOverdueCount,
    required this.myDueSoonCount,
    required this.groupTaskTotal,
    required this.groupTaskCompleted,
    required this.groupTaskOverdue,
  });

  final int meetingCount;
  final int upcomingMeetings;
  final int recentMeetings;
  final int myOpenCount;
  final int myInProgressCount;
  final int myCompletedCount;
  final int myOverdueCount;
  final int myDueSoonCount;
  final int groupTaskTotal;
  final int groupTaskCompleted;
  final int groupTaskOverdue;

  int get myOutstandingCount => myOpenCount + myInProgressCount;

  int get myTotalCount => myOutstandingCount + myCompletedCount;

  /// 0.0 – 1.0
  double get groupCompletionRate =>
      groupTaskTotal == 0 ? 0 : groupTaskCompleted / groupTaskTotal;

  int get groupCompletionPercent => (groupCompletionRate * 100).round();

  static DashboardStats from({
    required String uid,
    required List<Meeting> meetings,
    required List<ActionItem> actionItems,
    required int groupCount,
  }) {
    final List<Meeting> upcoming = upcomingFrom(meetings);
    final List<ActionItem> mine = actionItems
        .where((ActionItem item) => item.ownerId == uid)
        .toList();

    final DateTime soon = AppDate.todayStart.add(const Duration(days: 7));
    return DashboardStats(
      meetingCount: meetings.length,
      upcomingMeetings: upcoming.length,
      recentMeetings: groupCount == 0 ? 0 : recentFrom(meetings).length,
      myOpenCount: mine
          .where((ActionItem i) => i.status == ActionStatus.open)
          .length,
      myInProgressCount: mine
          .where((ActionItem i) => i.status == ActionStatus.inProgress)
          .length,
      myCompletedCount: mine
          .where((ActionItem i) => i.status == ActionStatus.done)
          .length,
      myOverdueCount: mine.where((ActionItem i) => i.isOverdue).length,
      myDueSoonCount: mine
          .where(
            (ActionItem i) =>
                !i.isDone &&
                i.dueDate != null &&
                !i.isOverdue &&
                AppDate.startOfDay(i.dueDate!).isBefore(soon),
          )
          .length,
      groupTaskTotal: actionItems.length,
      groupTaskCompleted: actionItems.where((ActionItem i) => i.isDone).length,
      groupTaskOverdue: actionItems.where((ActionItem i) => i.isOverdue).length,
    );
  }

  /// Scheduled in the future (or today), nearest first.
  static List<Meeting> upcomingFrom(List<Meeting> meetings) {
    final List<Meeting> result =
        meetings
            .where((Meeting m) => !m.isCompleted && !m.isProcessing)
            .where(
              (Meeting m) =>
                  !AppDate.startOfDay(m.scheduledAt)
                      .isBefore(AppDate.todayStart),
            )
            .toList()
          ..sort(
            (Meeting a, Meeting b) => a.scheduledAt.compareTo(b.scheduledAt),
          );
    return result;
  }

  /// Completed or already-started meetings, newest first.
  static List<Meeting> recentFrom(List<Meeting> meetings) {
    final List<Meeting> result =
        meetings
            .where(
              (Meeting m) =>
                  m.isCompleted ||
                  AppDate.startOfDay(m.scheduledAt)
                      .isBefore(AppDate.todayStart),
            )
            .toList()
          ..sort(
            (Meeting a, Meeting b) => b.scheduledAt.compareTo(a.scheduledAt),
          );
    return result;
  }
}
