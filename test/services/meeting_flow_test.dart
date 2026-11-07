import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_minutes_ai/core/errors/app_exception.dart';
import 'package:meeting_minutes_ai/models/action_item.dart';
import 'package:meeting_minutes_ai/models/app_user.dart';
import 'package:meeting_minutes_ai/models/group.dart';
import 'package:meeting_minutes_ai/models/group_member.dart';
import 'package:meeting_minutes_ai/models/meeting.dart';
import 'package:meeting_minutes_ai/models/minutes_draft.dart';
import 'package:meeting_minutes_ai/models/transcript.dart';
import 'package:meeting_minutes_ai/services/action_item_service.dart';
import 'package:meeting_minutes_ai/services/data/memory_data_store.dart';
import 'package:meeting_minutes_ai/services/group_service.dart';
import 'package:meeting_minutes_ai/services/meeting_service.dart';
import 'package:meeting_minutes_ai/services/transcript_service.dart';
import 'package:meeting_minutes_ai/services/user_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryDataStore store;
  late UserService users;
  late GroupService groups;
  late MeetingService meetings;
  late ActionItemService actionItems;
  late TranscriptService transcripts;

  final AppUser maria = AppUser(
    uid: 'u-maria',
    name: 'Maria Santos',
    email: 'maria@example.com',
    createdAt: DateTime(2026, 1, 1),
  );
  final AppUser alex = AppUser(
    uid: 'u-alex',
    name: 'Alex Kim',
    email: 'alex@example.com',
    createdAt: DateTime(2026, 1, 1),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = MemoryDataStore();
    await store.load();
    users = UserService(store);
    groups = GroupService(store, users);
    meetings = MeetingService(store);
    actionItems = ActionItemService(store);
    transcripts = TranscriptService(store);
    await store.setDocument('users/${maria.uid}', maria.toMap());
    await store.setDocument('users/${alex.uid}', alex.toMap());
  });

  tearDown(() {
    store.dispose();
  });

  Future<(Group, Meeting)> createMeetingWithGroup() async {
    final Group group = await groups.createGroup(
      name: 'Product Team',
      description: 'Weekly product sync',
      owner: maria,
    );
    await groups.addMemberByEmail(
      group: group,
      email: alex.email,
      actor: maria,
    );
    final Group refreshed = (await groups.getGroup(group.id))!;
    final Meeting meeting = await meetings.createMeeting(
      group: refreshed,
      createdBy: maria,
      title: 'Q2 planning',
      description: 'Plan the Q2 release',
      scheduledAt: DateTime(2026, 3, 2, 10),
      participants: <GroupMember>[
        GroupMember(
          userId: maria.uid,
          groupId: refreshed.id,
          name: maria.name,
          email: maria.email,
          role: GroupRole.owner,
          joinedAt: DateTime(2026, 3, 1),
        ),
        GroupMember(
          userId: alex.uid,
          groupId: refreshed.id,
          name: alex.name,
          email: alex.email,
          role: GroupRole.member,
          joinedAt: DateTime(2026, 3, 1),
        ),
      ],
    );
    return (refreshed, meeting);
  }

  test(
    'creating a group makes the owner a member with a usable invite code',
    () async {
      final Group group = await groups.createGroup(
        name: 'Product Team',
        description: 'Weekly product sync',
        owner: maria,
      );

      expect(group.memberIds, contains(maria.uid));
      expect(group.ownerId, maria.uid);
      expect(group.inviteCode.length, 6);
      expect(group.roleOf(maria.uid), GroupRole.owner);

      final List<GroupMember> members = await groups
          .watchMembers(group.id)
          .first;
      expect(members.single.userId, maria.uid);
      expect(members.single.role, GroupRole.owner);
    },
  );

  test(
    'joinWithCode adds a member and existing records become visible',
    () async {
      final Group group = await groups.createGroup(
        name: 'Product Team',
        description: '',
        owner: maria,
      );
      final Group joined = await groups.joinWithCode(
        code: group.inviteCode,
        user: alex,
      );

      expect(joined.memberIds, containsAll(<String>[maria.uid, alex.uid]));
      final Group reloaded = (await groups.getGroup(group.id))!;
      expect(reloaded.memberIds, contains(alex.uid));
      expect(await groups.roleOf(group.id, alex.uid), GroupRole.member);
    },
  );

  test(
    'recording consent, confirmation and action items persist correctly',
    () async {
      final Group group = await groups.createGroup(
        name: 'Product Team',
        description: '',
        owner: maria,
      );
      final Meeting meeting = await meetings.createMeeting(
        group: group,
        createdBy: maria,
        title: 'Q2 planning',
        description: 'Plan the release',
        scheduledAt: DateTime(2026, 3, 2, 10),
        participants: <GroupMember>[
          GroupMember(
            userId: maria.uid,
            groupId: group.id,
            name: maria.name,
            email: maria.email,
            role: GroupRole.owner,
            joinedAt: DateTime(2026, 3, 1),
          ),
          GroupMember(
            userId: alex.uid,
            groupId: group.id,
            name: alex.name,
            email: alex.email,
            role: GroupRole.member,
            joinedAt: DateTime(2026, 3, 1),
          ),
        ],
      );

      await meetings.recordConsent(meeting, maria.uid);
      await meetings.startRecording(meeting);
      await transcripts.save(
        meeting: meeting,
        group: group,
        text:
            'Maria: We decided to move the launch to 14 March.\n'
            'Alex: I will send the updated brief by Friday.',
        source: TranscriptSource.recorded,
      );

      final MinutesDraft draft = MinutesDraft(
        summary: 'The team agreed to move the launch to 14 March and update the brief.',
        keyPoints: <String>['Launch moved to 14 March'],
        decisions: <String>['Move the launch to 14 March'],
        actionItems: <ActionItemDraft>[
          ActionItemDraft(
            description: 'Send the updated brief',
            ownerId: alex.uid,
            ownerName: alex.name,
            dueDate: DateTime(2026, 3, 6),
            fromAi: true,
          ),
        ],
        openQuestions: <String>[],
      );

      await meetings.confirmMinutes(
        meeting: meeting,
        group: group,
        confirmer: maria,
        draft: draft,
      );

      final Meeting confirmed = (await meetings.getMeeting(meeting.id))!;
      expect(confirmed.minutesConfirmed, isTrue);
      expect(confirmed.status, MeetingStatus.completed);
      expect(confirmed.summary, draft.summary);

      final List<ActionItem> created = await actionItems.getMeetingItems(
        meeting.id,
      );
      expect(created, hasLength(1));
      expect(created.single.ownerId, alex.uid);
      expect(created.single.ownerName, alex.name);
      expect(created.single.dueDate, DateTime(2026, 3, 6));
      expect(created.single.source, ActionSource.ai);
      expect(created.single.confirmed, isTrue);
      expect(created.single.memberIds, group.memberIds);

      expect(
        (await meetings.getDecisions(meeting.id)).single.text,
        draft.decisions.single,
      );

      await actionItems.updateStatus(
        item: created.single,
        status: ActionStatus.done,
        actorId: alex.uid,
        role: GroupRole.member,
      );

      final ActionItem completed = (await actionItems.getMeetingItems(
        meeting.id,
      )).single;
      expect(completed.status, ActionStatus.done);
      expect(completed.completedAt, isNotNull);
    },
  );

  test('members cannot change tasks assigned to someone else', () async {
    final (Group group, Meeting meeting) = await createMeetingWithGroup();
    final ActionItem task = await actionItems.createItem(
      groupId: group.id,
      groupName: group.name,
      meetingId: meeting.id,
      meetingTitle: meeting.title,
      meetingDate: meeting.scheduledAt,
      description: 'Send the brief',
      memberIds: group.memberIds,
      ownerId: maria.uid,
      ownerName: maria.name,
    );

    await expectLater(
      actionItems.updateStatus(
        item: task,
        status: ActionStatus.done,
        actorId: alex.uid,
        role: GroupRole.member,
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
  });

  test(
    'unfinished work carries over into the next meeting without duplication',
    () async {
      final (Group group, Meeting meeting) = await createMeetingWithGroup();
      final ActionItem open = await actionItems.createItem(
        groupId: group.id,
        groupName: group.name,
        meetingId: meeting.id,
        meetingTitle: meeting.title,
        meetingDate: meeting.scheduledAt,
        description: 'Finalise the launch checklist',
        memberIds: group.memberIds,
        ownerId: maria.uid,
        ownerName: maria.name,
        dueDate: DateTime(2026, 3, 20),
      );
      await actionItems.createItem(
        groupId: group.id,
        groupName: group.name,
        meetingId: meeting.id,
        meetingTitle: meeting.title,
        meetingDate: meeting.scheduledAt,
        description: 'Already completed task',
        memberIds: group.memberIds,
        ownerId: maria.uid,
        ownerName: maria.name,
        status: ActionStatus.done,
      );

      final Meeting next = await meetings.createMeeting(
        group: group,
        createdBy: maria,
        title: 'Follow-up',
        description: '',
        scheduledAt: DateTime(2026, 3, 9, 10),
        participants: <GroupMember>[],
      );

      final List<ActionItem> carried = await actionItems.getCarriedOverItems(
        group.id,
        forMeetingId: next.id,
      );
      expect(carried.map((ActionItem item) => item.id), <String>[open.id]);

      // Carryover is a view, not a copy.
      final List<ActionItem> groupItems = await actionItems.getGroupItems(
        group.id,
      );
      expect(groupItems, hasLength(2));
    },
  );
}
