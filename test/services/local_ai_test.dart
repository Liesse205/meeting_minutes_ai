import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';
import 'package:meeting_minutes_ai/models/meeting_analysis.dart';
import 'package:meeting_minutes_ai/services/ai/local_heuristic_ai_service.dart';

void main() {
  const LocalHeuristicAiService ai = LocalHeuristicAiService();

  test(
    'extracts decisions, owners and explicit deadlines from the transcript',
    () async {
      final MeetingAnalysis analysis = await ai.analyzeTranscript(
        transcript:
            'Maria: We decided to move the launch to 14 March.\n'
            'Alex: I will send the updated brief by Friday.\n'
            'Maria: Great, and the budget is still under review.',
        participants: const <MeetingParticipant>[
          MeetingParticipant(userId: 'u-maria', name: 'Maria Santos'),
          MeetingParticipant(userId: 'u-alex', name: 'Alex Kim'),
        ],
        meetingDate: DateTime(2026, 3, 2), // Monday
        meetingTitle: 'Launch planning',
      );

      expect(analysis.decisions, isNotEmpty);
      expect(
        analysis.decisions.first.toLowerCase(),
        contains('move the launch to 14 march'),
      );
      expect(analysis.actionItems, isNotEmpty);

      final AnalyzedActionItem sendBrief = analysis.actionItems.firstWhere(
        (AnalyzedActionItem item) =>
            item.description.toLowerCase().contains('send'),
      );
      expect(sendBrief.ownerId, 'u-alex');
      expect(sendBrief.ownerName, 'Alex Kim');
      expect(sendBrief.dueDate, DateTime(2026, 3, 6));
      expect(sendBrief.status, ActionStatus.open);
    },
  );

  test('never invents an owner or deadline when none was stated', () async {
    final MeetingAnalysis analysis = await ai.analyzeTranscript(
      transcript: 'Action item: prepare the budget for the next release.',
      participants: const <MeetingParticipant>[
        MeetingParticipant(userId: 'u-maria', name: 'Maria Santos'),
      ],
      meetingDate: DateTime(2026, 3, 2),
    );

    final AnalyzedActionItem item = analysis.actionItems.single;
    expect(item.description.toLowerCase(), contains('prepare the budget'));
    expect(item.ownerId, isNull);
    expect(item.ownerName, isNull);
    expect(item.dueDate, isNull);
  });

  test('records unresolved questions separately from decisions', () async {
    final MeetingAnalysis analysis = await ai.analyzeTranscript(
      transcript:
          'Alex: Do we have budget approval for the launch?\n'
          'Maria: We agreed to ask finance for a decision next week.',
      participants: const <MeetingParticipant>[
        MeetingParticipant(userId: 'u-maria', name: 'Maria Santos'),
        MeetingParticipant(userId: 'u-alex', name: 'Alex Kim'),
      ],
      meetingDate: DateTime(2026, 3, 2),
    );

    expect(analysis.openQuestions, isNotEmpty);
    expect(
      analysis.openQuestions.first.toLowerCase(),
      contains('budget approval'),
    );
    expect(analysis.decisions, isNotEmpty);
    expect(analysis.notice, contains('rule-based'));
  });

  test(
    'transcription is reported as unavailable instead of simulated',
    () async {
      expect(ai.canTranscribe, isFalse);
      await expectLater(
        ai.transcribeAudio(
          meetingId: 'm1',
          storagePath: 'meetings/g1/m1/audio.m4a',
        ),
        throwsA(isA<Exception>()),
      );
    },
  );
}
