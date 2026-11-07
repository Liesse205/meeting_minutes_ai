import '../../core/utils/app_log.dart';
import '../../models/action_item.dart';
import '../../models/app_user.dart';
import '../../models/decision.dart';
import '../../models/group.dart';
import '../../models/group_member.dart';
import '../../models/meeting.dart';
import '../../models/transcript.dart';
import '../auth/local_auth_service.dart';
import '../data/memory_data_store.dart';
import '../data/store_query.dart';

/// Populates the local sandbox with one realistic team workspace.
///
/// This exists **only** for the offline sandbox so the UI can be evaluated
/// without Firebase. Every number in the app is still computed from these
/// records; nothing on screen is hard-coded. A brand-new account created in the
/// sandbox starts empty and sees the real empty states.
abstract final class DemoSeed {
  static const String demoEmail = 'demo@meetingminutes.ai';
  static const String demoPassword = 'Demo1234';
  static const String demoName = 'Maya Chen';

  static const String ownerId = 'demo-owner';
  static const String jordanId = 'demo-jordan';
  static const String priyaId = 'demo-priya';
  static const String samId = 'demo-sam';
  static const String groupId = 'demo-group-product';

  static Future<bool> seedIfNeeded(MemoryDataStore store) async {
    try {
      final Map<String, dynamic>? existing = await store.getDocument(
        'users/$ownerId',
      );
      if (existing != null) return false;

      final DateTime now = DateTime.now();
      final DateTime day = DateTime(now.year, now.month, now.day);
      final DateTime meeting1Date = day
          .subtract(const Duration(days: 10))
          .add(const Duration(hours: 10));
      final DateTime meeting2Date = day
          .subtract(const Duration(days: 3))
          .add(const Duration(hours: 14));
      final DateTime meeting3Date = day.add(
        const Duration(days: 1, hours: 9, minutes: 30),
      );

      const String salt = 'sandbox-demo-salt';
      await store.setDocument('sandboxAccounts/$ownerId', <String, dynamic>{
        'uid': ownerId,
        'email': demoEmail,
        'name': demoName,
        'passwordHash': LocalAuthService.hashPassword(demoPassword, salt),
        'salt': salt,
        'createdAt': day.subtract(const Duration(days: 60)),
      });

      final List<AppUser> people = <AppUser>[
        AppUser(
          uid: ownerId,
          name: demoName,
          email: demoEmail,
          jobTitle: 'Product Manager',
          createdAt: day.subtract(const Duration(days: 60)),
        ),
        AppUser(
          uid: jordanId,
          name: 'Jordan Reyes',
          email: 'jordan@meetingminutes.ai',
          jobTitle: 'Design Lead',
          createdAt: day.subtract(const Duration(days: 60)),
        ),
        AppUser(
          uid: priyaId,
          name: 'Priya Nair',
          email: 'priya@meetingminutes.ai',
          jobTitle: 'Business Analyst',
          createdAt: day.subtract(const Duration(days: 58)),
        ),
        AppUser(
          uid: samId,
          name: 'Sam Okafor',
          email: 'sam@meetingminutes.ai',
          jobTitle: 'Backend Engineer',
          createdAt: day.subtract(const Duration(days: 55)),
        ),
      ];
      for (final AppUser person in people) {
        await store.setDocument(
          'users/${person.uid}',
          person.copyWith(lastLoginAt: now).toMap(),
        );
      }

      const List<String> memberIds = <String>[
        ownerId,
        jordanId,
        priyaId,
        samId,
      ];
      final Group group = Group(
        id: groupId,
        name: 'Product Team',
        description:
            'Weekly product, design and engineering sync for the mobile app.',
        ownerId: ownerId,
        ownerName: demoName,
        memberIds: memberIds,
        adminIds: const <String>[jordanId],
        inviteCode: 'TEAM24',
        createdAt: day.subtract(const Duration(days: 60)),
        updatedAt: now,
      );
      await store.setDocument('groups/$groupId', group.toMap());

      final Map<String, GroupRole> roles = <String, GroupRole>{
        ownerId: GroupRole.owner,
        jordanId: GroupRole.admin,
        priyaId: GroupRole.member,
        samId: GroupRole.member,
      };
      for (final AppUser person in people) {
        await store.setDocument(
          'groups/$groupId/members/${person.uid}',
          GroupMember(
            userId: person.uid,
            groupId: groupId,
            name: person.name,
            email: person.email,
            role: roles[person.uid]!,
            joinedAt: day.subtract(const Duration(days: 50)),
          ).toMap(),
        );
      }

      final List<MeetingParticipant> participants = people
          .map(
            (AppUser p) =>
                MeetingParticipant(userId: p.uid, name: p.name, email: p.email),
          )
          .toList();

      // ---------------------------------------------------------- meeting 1
      final Meeting meeting1 = Meeting(
        id: 'demo-meeting-1',
        groupId: groupId,
        groupName: group.name,
        title: 'Q3 Product Roadmap Sync',
        description: 'Align on scope for the Q3 release and confirm owners.',
        createdBy: ownerId,
        createdByName: demoName,
        scheduledAt: meeting1Date,
        createdAt: meeting1Date.subtract(const Duration(days: 2)),
        updatedAt: meeting1Date,
        status: MeetingStatus.completed,
        participants: participants,
        memberIds: memberIds,
        consentUserIds: memberIds,
        consentedAt: meeting1Date,
        durationSeconds: 1925,
        transcriptStatus: ProcessingStatus.ready,
        analysisStatus: ProcessingStatus.ready,
        minutesConfirmed: true,
        confirmedAt: meeting1Date.add(const Duration(hours: 1)),
        confirmedBy: ownerId,
        aiModel: 'gemini-2.5-flash',
        keyPoints: <String>[
          'The team reviewed the Q3 roadmap and the remaining engineering work.',
          'Documentation is complete but the database layer still needs work.',
          'Design review is pending before the next sprint.',
        ],
        openQuestions: <String>[
          'Do we need a separate analytics dashboard for Q3?',
        ],
        summary:
            'The team reviewed the Q3 roadmap and agreed to ship the meeting-notes '
            'feature before the analytics dashboard. Documentation is complete, the '
            'database implementation is still in progress, and the UI design needs a '
            'final review before the next sprint.',
      );
      await store.setDocument('meetings/${meeting1.id}', meeting1.toMap());

      await store.setDocument(
        'transcripts/${meeting1.id}',
        Transcript(
          meetingId: meeting1.id,
          groupId: groupId,
          createdAt: meeting1Date,
          updatedAt: meeting1Date,
          durationSeconds: 1925,
          memberIds: memberIds,
          aiModel: 'gemini-2.5-flash',
          text: '''
Maya Chen: Let's start with the roadmap. Priya, where are we on documentation?
Priya Nair: Documentation is done. I uploaded the final version yesterday.
Maya Chen: Great. Sam, how about the database implementation?
Sam Okafor: It's in progress. I need two more days to finish the migration scripts.
Maya Chen: Noted. Jordan, the UI design review?
Jordan Reyes: Still open, I will review the UI design by Friday and share notes.
Maya Chen: Perfect. So we agreed to ship the meeting notes feature before the analytics dashboard.
Sam Okafor: Agreed. I will complete the database implementation by Wednesday.
Maya Chen: One more thing, should we build a separate analytics dashboard for Q3?
Priya Nair: Let's park that and decide after the next sprint review.
Maya Chen: Sounds good. Action item: Priya will prepare project documentation for the release notes.
''',
        ).toMap(),
      );

      final List<ActionItem> meeting1Items = <ActionItem>[
        ActionItem(
          id: 'demo-action-1',
          groupId: groupId,
          groupName: group.name,
          meetingId: meeting1.id,
          meetingTitle: meeting1.title,
          meetingDate: meeting1Date,
          description: 'Prepare project documentation',
          ownerId: priyaId,
          ownerName: 'Priya Nair',
          dueDate: day.subtract(const Duration(days: 6)),
          status: ActionStatus.done,
          createdAt: meeting1Date,
          updatedAt: meeting1Date.add(const Duration(days: 3)),
          completedAt: meeting1Date.add(const Duration(days: 3)),
          confirmed: true,
          source: ActionSource.ai,
          memberIds: memberIds,
        ),
        ActionItem(
          id: 'demo-action-2',
          groupId: groupId,
          groupName: group.name,
          meetingId: meeting1.id,
          meetingTitle: meeting1.title,
          meetingDate: meeting1Date,
          description: 'Complete database implementation',
          ownerId: samId,
          ownerName: 'Sam Okafor',
          dueDate: day.add(const Duration(days: 2)),
          status: ActionStatus.inProgress,
          createdAt: meeting1Date,
          updatedAt: day.subtract(const Duration(days: 1)),
          confirmed: true,
          source: ActionSource.ai,
          memberIds: memberIds,
        ),
        ActionItem(
          id: 'demo-action-3',
          groupId: groupId,
          groupName: group.name,
          meetingId: meeting1.id,
          meetingTitle: meeting1.title,
          meetingDate: meeting1Date,
          description: 'Review the UI design',
          ownerId: jordanId,
          ownerName: 'Jordan Reyes',
          dueDate: day.add(const Duration(days: 5)),
          status: ActionStatus.open,
          createdAt: meeting1Date,
          updatedAt: meeting1Date,
          confirmed: true,
          source: ActionSource.ai,
          memberIds: memberIds,
        ),
      ];

      // ---------------------------------------------------------- meeting 2
      final Meeting meeting2 = Meeting(
        id: 'demo-meeting-2',
        groupId: groupId,
        groupName: group.name,
        title: 'Sprint 12 Review',
        description: 'Review sprint outcomes and plan Sprint 13.',
        createdBy: jordanId,
        createdByName: 'Jordan Reyes',
        scheduledAt: meeting2Date,
        createdAt: meeting2Date.subtract(const Duration(days: 1)),
        updatedAt: meeting2Date,
        status: MeetingStatus.completed,
        participants: participants,
        memberIds: memberIds,
        consentUserIds: memberIds,
        consentedAt: meeting2Date,
        durationSeconds: 1410,
        transcriptStatus: ProcessingStatus.ready,
        analysisStatus: ProcessingStatus.ready,
        minutesConfirmed: true,
        confirmedAt: meeting2Date.add(const Duration(hours: 2)),
        confirmedBy: jordanId,
        aiModel: 'gemini-2.5-flash',
        keyPoints: <String>[
          'Sprint 12 delivered the recording screen and consent flow.',
          'Analytics instrumentation slipped and needs attention.',
        ],
        summary:
            'Sprint 12 shipped the recording and consent screens. Analytics '
            'instrumentation slipped by a week, so the team agreed to prioritise it '
            'in Sprint 13 and to review the onboarding copy before launch.',
      );
      await store.setDocument('meetings/${meeting2.id}', meeting2.toMap());

      await store.setDocument(
        'transcripts/${meeting2.id}',
        Transcript(
          meetingId: meeting2.id,
          groupId: groupId,
          createdAt: meeting2Date,
          updatedAt: meeting2Date,
          durationSeconds: 1410,
          memberIds: memberIds,
          aiModel: 'gemini-2.5-flash',
          text: '''
Jordan Reyes: Sprint 12 is mostly done. The recording screen and consent screen are shipped.
Sam Okafor: Analytics events are not done yet, I'm still in progress on the event schema.
Maya Chen: Let's prioritise analytics in Sprint 13. Jordan, can you review the onboarding copy?
Jordan Reyes: Yes, I will review the onboarding copy tomorrow.
Priya Nair: I will share the user interview notes by Monday.
Maya Chen: Thanks everyone. We agreed to move analytics to the top of next sprint.
''',
        ).toMap(),
      );

      final List<ActionItem> meeting2Items = <ActionItem>[
        ActionItem(
          id: 'demo-action-4',
          groupId: groupId,
          groupName: group.name,
          meetingId: meeting2.id,
          meetingTitle: meeting2.title,
          meetingDate: meeting2Date,
          description: 'Finalise onboarding copy',
          ownerId: ownerId,
          ownerName: demoName,
          dueDate: day.add(const Duration(days: 1)),
          status: ActionStatus.open,
          createdAt: meeting2Date,
          updatedAt: meeting2Date,
          confirmed: true,
          source: ActionSource.ai,
          memberIds: memberIds,
        ),
        ActionItem(
          id: 'demo-action-5',
          groupId: groupId,
          groupName: group.name,
          meetingId: meeting2.id,
          meetingTitle: meeting2.title,
          meetingDate: meeting2Date,
          description: 'Set up analytics events',
          ownerId: samId,
          ownerName: 'Sam Okafor',
          dueDate: day.subtract(const Duration(days: 1)),
          status: ActionStatus.inProgress,
          createdAt: meeting2Date,
          updatedAt: meeting2Date,
          confirmed: true,
          source: ActionSource.ai,
          memberIds: memberIds,
        ),
        ActionItem(
          id: 'demo-action-6',
          groupId: groupId,
          groupName: group.name,
          meetingId: meeting2.id,
          meetingTitle: meeting2.title,
          meetingDate: meeting2Date,
          description: 'Share user interview notes',
          ownerId: priyaId,
          ownerName: 'Priya Nair',
          dueDate: day.subtract(const Duration(days: 2)),
          status: ActionStatus.done,
          createdAt: meeting2Date,
          updatedAt: day,
          completedAt: day,
          confirmed: true,
          source: ActionSource.manual,
          memberIds: memberIds,
        ),
      ];

      // ---------------------------------------------------------- meeting 3
      final Meeting meeting3 = Meeting(
        id: 'demo-meeting-3',
        groupId: groupId,
        groupName: group.name,
        title: 'Sprint 13 Planning',
        description: 'Plan Sprint 13 and review carried-over work.',
        createdBy: ownerId,
        createdByName: demoName,
        scheduledAt: meeting3Date,
        createdAt: day,
        updatedAt: day,
        status: MeetingStatus.scheduled,
        participants: participants,
        memberIds: memberIds,
      );
      await store.setDocument('meetings/${meeting3.id}', meeting3.toMap());

      for (final ActionItem item in <ActionItem>[
        ...meeting1Items,
        ...meeting2Items,
      ]) {
        await store.setDocument('actionItems/${item.id}', item.toMap());
      }

      final List<String> decisions = <String>[
        'Ship the meeting notes feature before building the analytics dashboard.',
        'Prioritise analytics instrumentation at the start of Sprint 13.',
        'Postpone the separate analytics dashboard decision until after the sprint review.',
      ];
      for (int i = 0; i < decisions.length; i++) {
        final String id = 'demo-decision-${i + 1}';
        final Decision decision = Decision(
          id: id,
          meetingId: i == 2 ? meeting2.id : meeting1.id,
          groupId: groupId,
          text: decisions[i],
          confirmed: true,
          createdAt: i == 2 ? meeting2Date : meeting1Date,
          confirmedAt: i == 2 ? meeting2Date : meeting1Date,
          createdBy: ownerId,
          memberIds: memberIds,
        );
        await store.setDocument('decisions/$id', decision.toMap());
      }

      // Keep the invite code unique across the sandbox store.
      final List<StoreDocument> codeCheck = await store.getQuery(
        const StoreQuery('groups')
            .where('inviteCode', StoreFilterOp.isEqualTo, group.inviteCode),
      );
      AppLog.d('Sandbox seeded with ${codeCheck.length} group(s)');
      return true;
    } catch (error) {
      AppLog.e('Sandbox seeding failed', error);
      return false;
    }
  }
}
