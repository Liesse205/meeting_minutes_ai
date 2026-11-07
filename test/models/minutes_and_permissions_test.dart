import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/group_member.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';
import 'package:meeting_minutes_ai/models/meeting_analysis.dart';
import 'package:meeting_minutes_ai/models/minutes_draft.dart';

ActionItem item({
  required String id,
  required String ownerId,
  ActionStatus status = ActionStatus.open,
  DateTime? dueDate,
  String meetingId = 'meeting-1',
}) {
  return ActionItem(
    id: id,
    groupId: 'group-1',
    description: 'Task $id',
    status: status,
    createdAt: DateTime(2026, 3, 1),
    updatedAt: DateTime(2026, 3, 1),
    ownerId: ownerId,
    ownerName: ownerId,
    dueDate: dueDate,
    meetingId: meetingId,
  );
}

void main() {
  group('MinutesDraft', () {
    test('validates summary and content before confirmation', () {
      final MinutesDraft empty = MinutesDraft(
        summary: 'short',
        keyPoints: <String>[],
        decisions: <String>[],
        actionItems: <ActionItemDraft>[],
        openQuestions: <String>[],
      );
      expect(
        empty.validate(),
        'Add a short summary before confirming the minutes.',
      );

      final MinutesDraft noContent = MinutesDraft(
        summary: 'The team met and reviewed the launch plan for March.',
        keyPoints: <String>[],
        decisions: <String>[],
        actionItems: <ActionItemDraft>[],
        openQuestions: <String>[],
      );
      expect(
        noContent.validate(),
        'Confirm at least one decision or action item.',
      );

      final MinutesDraft tooShort = MinutesDraft(
        summary: 'The team met and reviewed the launch plan for March.',
        keyPoints: <String>[],
        decisions: <String>['Ship on 14 March'],
        actionItems: <ActionItemDraft>[ActionItemDraft(description: 'abc')],
        openQuestions: <String>[],
      );
      expect(tooShort.validate(), 'Every action item needs a description.');

      final MinutesDraft valid = MinutesDraft(
        summary: 'The team met and reviewed the launch plan for March.',
        keyPoints: <String>['Launch remains on track'],
        decisions: <String>['Ship on 14 March'],
        actionItems: <ActionItemDraft>[
          ActionItemDraft(
            description: 'Send the brief',
            ownerId: 'u1',
            ownerName: 'Maria',
            dueDate: DateTime(2026, 3, 6),
          ),
        ],
        openQuestions: <String>[],
      );
      expect(valid.validate(), isNull);
      expect(valid.unassignedCount, 0);
      expect(valid.missingDeadlineCount, 0);
    });

    test('counts unassigned items and items without deadlines', () {
      final MinutesDraft draft = MinutesDraft(
        summary: 'A sufficiently long summary for the meeting.',
        keyPoints: <String>[],
        decisions: <String>['Decision'],
        actionItems: <ActionItemDraft>[
          ActionItemDraft(description: 'One'),
          ActionItemDraft(description: 'Two', ownerId: 'u1', ownerName: 'Alex'),
          ActionItemDraft(
            description: 'Three',
            ownerId: 'u2',
            ownerName: 'Maria',
          ),
        ],
        openQuestions: <String>[],
      );
      expect(draft.unassignedCount, 1);
      expect(draft.missingDeadlineCount, 3);
    });

    test('converts from an AI analysis without inventing owners', () {
      final MeetingAnalysis analysis = MeetingAnalysis.fromAiJson(
        <String, dynamic>{
          'summary':
              'The team reviewed the roadmap and agreed on the next release.',
          'decisions': <String>['Release on 14 March'],
          'actionItems': <Map<String, dynamic>>[
            <String, dynamic>{
              'description': 'Update the brief',
              'owner': 'Ghost',
            },
          ],
        },
        participants: const <MeetingParticipant>[],
        meetingDate: DateTime(2026, 3, 2),
      );
      final MinutesDraft draft = MinutesDraft.fromAnalysis(analysis);
      expect(draft.actionItems.single.isUnassigned, isTrue);
      expect(draft.actionItems.single.ownerLabel, 'Unassigned');
      expect(draft.actionItems.single.fromAi, isTrue);
    });
  });

  group('ActionItemPermissions', () {
    const GroupRole ownerRole = GroupRole.owner;
    const GroupRole adminRole = GroupRole.admin;
    const GroupRole memberRole = GroupRole.member;

    test('members can only change the status of their own task', () {
      final ActionItem mine = item(id: 'a', ownerId: 'u1');
      final ActionItem someoneElse = item(id: 'b', ownerId: 'u2');
      expect(
        ActionItemPermissions.canChangeStatus(
          mine,
          uid: 'u1',
          role: memberRole,
        ),
        isTrue,
      );
      expect(
        ActionItemPermissions.canChangeStatus(
          someoneElse,
          uid: 'u1',
          role: memberRole,
        ),
        isFalse,
      );
      expect(
        ActionItemPermissions.canChangeStatus(mine, uid: 'u1', role: null),
        isFalse,
      );
    });

    test('admins and owners can edit and delete any task', () {
      final ActionItem someoneElse = item(id: 'b', ownerId: 'u2');
      for (final GroupRole role in <GroupRole>[ownerRole, adminRole]) {
        expect(
          ActionItemPermissions.canChangeStatus(
            someoneElse,
            uid: 'u1',
            role: role,
          ),
          isTrue,
        );
        expect(
          ActionItemPermissions.canEditDetails(
            someoneElse,
            uid: 'u1',
            role: role,
          ),
          isTrue,
        );
        expect(
          ActionItemPermissions.canDelete(someoneElse, uid: 'u1', role: role),
          isTrue,
        );
      }
      expect(
        ActionItemPermissions.canDelete(
          someoneElse,
          uid: 'u1',
          role: memberRole,
        ),
        isFalse,
      );
    });

    test('carryover returns unfinished work from earlier meetings only', () {
      final List<ActionItem> items = <ActionItem>[
        item(id: 'old-open', ownerId: 'u1', dueDate: DateTime(2026, 3, 9)),
        item(id: 'old-late', ownerId: 'u1', dueDate: DateTime(2026, 3, 20)),
        item(id: 'old-done', ownerId: 'u1', status: ActionStatus.done),
        item(id: 'current', ownerId: 'u1', meetingId: 'meeting-2'),
        item(id: 'unlinked', ownerId: 'u1', meetingId: ''),
      ];

      final List<ActionItem> carried = ActionItemPermissions.carriedOver(
        items,
        'meeting-2',
      );
      expect(carried.map((ActionItem i) => i.id), <String>[
        'old-open',
        'old-late',
      ]);
    });
  });
}
