import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/dashboard_stats.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';

Meeting meeting({
  required String id,
  required DateTime scheduledAt,
  MeetingStatus status = MeetingStatus.scheduled,
}) {
  return Meeting(
    id: id,
    groupId: 'group-1',
    title: 'Meeting $id',
    createdBy: 'u1',
    createdAt: DateTime(2026, 1, 1),
    scheduledAt: scheduledAt,
    status: status,
  );
}

ActionItem action({
  required String id,
  required String ownerId,
  required ActionStatus status,
  DateTime? dueDate,
}) {
  return ActionItem(
    id: id,
    groupId: 'group-1',
    description: 'Action $id',
    status: status,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    ownerId: ownerId,
    ownerName: ownerId,
    dueDate: dueDate,
  );
}

void main() {
  test('dashboard numbers are derived from the supplied records', () {
    final DateTime now = DateTime.now();
    final List<Meeting> meetings = <Meeting>[
      meeting(id: 'future', scheduledAt: now.add(const Duration(days: 2))),
      meeting(id: 'past', scheduledAt: now.subtract(const Duration(days: 5))),
      meeting(
        id: 'done',
        scheduledAt: now.subtract(const Duration(days: 10)),
        status: MeetingStatus.completed,
      ),
      meeting(
        id: 'processing',
        scheduledAt: now.add(const Duration(days: 1)),
        status: MeetingStatus.processing,
      ),
    ];
    final List<ActionItem> items = <ActionItem>[
      action(
        id: 'a',
        ownerId: 'u1',
        status: ActionStatus.open,
        dueDate: now.add(const Duration(days: 2)),
      ),
      action(
        id: 'b',
        ownerId: 'u1',
        status: ActionStatus.inProgress,
        dueDate: now.subtract(const Duration(days: 2)),
      ),
      action(id: 'c', ownerId: 'u1', status: ActionStatus.done),
      action(
        id: 'd',
        ownerId: 'u2',
        status: ActionStatus.open,
        dueDate: now.add(const Duration(days: 30)),
      ),
    ];

    final DashboardStats stats = DashboardStats.from(
      uid: 'u1',
      meetings: meetings,
      actionItems: items,
      groupCount: 1,
    );

    expect(stats.meetingCount, 4);
    expect(stats.upcomingMeetings, 1);
    expect(stats.myOpenCount, 1);
    expect(stats.myInProgressCount, 1);
    expect(stats.myCompletedCount, 1);
    expect(stats.myOutstandingCount, 2);
    expect(stats.myTotalCount, 3);
    expect(stats.myOverdueCount, 1);
    expect(stats.groupTaskTotal, 4);
    expect(stats.groupTaskCompleted, 1);
    expect(stats.groupCompletionPercent, 25);
  });

  test('upcoming meetings are future-facing and sorted nearest first', () {
    final DateTime now = DateTime.now();
    final List<Meeting> upcoming = DashboardStats.upcomingFrom(<Meeting>[
      meeting(id: 'later', scheduledAt: now.add(const Duration(days: 4))),
      meeting(id: 'sooner', scheduledAt: now.add(const Duration(days: 1))),
      meeting(
        id: 'completed',
        scheduledAt: now.add(const Duration(days: 2)),
        status: MeetingStatus.completed,
      ),
    ]);
    expect(upcoming.map((Meeting m) => m.id), <String>['sooner', 'later']);
  });

  test('recent meetings include completed and past meetings, newest first', () {
    final DateTime now = DateTime.now();
    final List<Meeting> recent = DashboardStats.recentFrom(<Meeting>[
      meeting(id: 'one', scheduledAt: now.subtract(const Duration(days: 2))),
      meeting(
        id: 'done',
        scheduledAt: now.subtract(const Duration(days: 8)),
        status: MeetingStatus.completed,
      ),
      meeting(id: 'future', scheduledAt: now.add(const Duration(days: 3))),
    ]);
    expect(recent.map((Meeting m) => m.id), <String>['one', 'done']);
  });
}
