import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';
import 'package:meeting_minutes_ai/models/meeting_analysis.dart';

void main() {
  const List<MeetingParticipant> participants = <MeetingParticipant>[
    MeetingParticipant(
      userId: 'u-alex',
      name: 'Alex Kim',
      email: 'alex@example.com',
    ),
    MeetingParticipant(
      userId: 'u-maria',
      name: 'Maria Santos',
      email: 'maria@example.com',
    ),
  ];

  test(
    'only real participants become owners and invalid deadlines are dropped',
    () {
      final MeetingAnalysis analysis = MeetingAnalysis.fromAiJson(
        <String, dynamic>{
          'summary': 'The team reviewed the launch plan.',
          'keyPoints': <String>[
            'Launch is currently planned for March',
            'launch is currently planned for march',
          ],
          'decisions': <String>['Move the launch to 14 March'],
          'actionItems': <Map<String, dynamic>>[
            <String, dynamic>{
              'description': 'Send the revised brief',
              'owner': 'Alex',
              'dueDate': '2026-03-06',
            },
            <String, dynamic>{
              'description': 'Book the customer demo room',
              'owner': 'Ghost Person',
              'dueDate': 'not-a-date',
            },
          ],
          'openQuestions': <String>['Do we need legal review?'],
        },
        participants: participants,
        meetingDate: DateTime(2026, 3, 2),
        model: 'gemini-test',
      );

      expect(analysis.summary, 'The team reviewed the launch plan.');
      expect(analysis.keyPoints, hasLength(1));
      expect(analysis.decisions, <String>['Move the launch to 14 March']);
      expect(analysis.actionItems, hasLength(2));

      final AnalyzedActionItem owned = analysis.actionItems.first;
      expect(owned.ownerId, 'u-alex');
      expect(owned.ownerName, 'Alex Kim');
      expect(owned.dueDate, DateTime(2026, 3, 6));

      final AnalyzedActionItem unowned = analysis.actionItems.last;
      expect(unowned.ownerId, isNull);
      expect(unowned.ownerName, isNull);
      expect(unowned.dueDate, isNull);
    },
  );

  test('rejects implausible deadlines and duplicate action items', () {
    final MeetingAnalysis analysis = MeetingAnalysis.fromAiJson(
      <String, dynamic>{
        'summary': 'Short meeting.',
        'actionItems': <Map<String, dynamic>>[
          <String, dynamic>{
            'task': 'Prepare the budget',
            'assignee': 'Maria Santos',
            'deadline': '1999-01-01',
          },
          <String, dynamic>{
            'task': 'prepare the budget',
            'assignee': 'Maria Santos',
            'deadline': '2026-03-10',
          },
        ],
      },
      participants: participants,
      meetingDate: DateTime(2026, 3, 2),
    );

    expect(analysis.actionItems, hasLength(1));
    expect(analysis.actionItems.single.ownerId, 'u-maria');
    expect(analysis.actionItems.single.dueDate, isNull);
  });

  test('unwraps a nested result payload and reads statuses', () {
    final MeetingAnalysis analysis = MeetingAnalysis.fromAiJson(
      <String, dynamic>{
        'result': <String, dynamic>{
          'summary': 'A nested summary that is long enough.',
          'actionItems': <Map<String, dynamic>>[
            <String, dynamic>{
              'description': 'Review the designs',
              'owner': 'Maria Santos',
              'status': 'in progress',
            },
          ],
        },
      },
      participants: participants,
      meetingDate: DateTime(2026, 3, 2),
    );

    expect(analysis.summary, 'A nested summary that is long enough.');
    expect(analysis.actionItems.single.status, ActionStatus.inProgress);
  });

  test('round-trips through the stored map', () {
    final MeetingAnalysis original = MeetingAnalysis.fromAiJson(
      <String, dynamic>{
        'summary': 'The team agreed on the next steps.',
        'keyPoints': <String>['Faster onboarding'],
        'decisions': <String>['Adopt the new flow'],
        'actionItems': <Map<String, dynamic>>[
          <String, dynamic>{
            'description': 'Draft the flow',
            'owner': 'Alex Kim',
          },
        ],
        'openQuestions': <String>['Who owns support?'],
      },
      participants: participants,
      meetingDate: DateTime(2026, 3, 2),
      model: 'gemini-test',
    );

    final MeetingAnalysis restored = MeetingAnalysis.fromMap(original.toMap());
    expect(restored.summary, original.summary);
    expect(restored.keyPoints, original.keyPoints);
    expect(restored.decisions, original.decisions);
    expect(restored.actionItems.single.ownerId, 'u-alex');
    expect(restored.openQuestions, original.openQuestions);
    expect(restored.model, 'gemini-test');
  });
}
