import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/text_helpers.dart';
import '../../models/action_item.dart';
import '../../models/app_user.dart';
import '../../models/dashboard_stats.dart';
import '../../models/group_member.dart';
import '../../models/meeting.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/app_services.dart';
import '../../widgets/action_item_tile.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/meeting_card.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/state_views.dart';

/// The live home dashboard. Every number is derived from the user's real
/// meetings, groups and action items.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AuthProvider auth = context.watch<AuthProvider>();
    final ProfileProvider profileProvider = context.watch<ProfileProvider>();
    final MeetingProvider meetingProvider = context.watch<MeetingProvider>();
    final ActionItemProvider taskProvider = context.watch<ActionItemProvider>();
    final GroupProvider groupProvider = context.watch<GroupProvider>();
    final AppServices services = context.read<AppServices>();

    final AppUser? user = profileProvider.profile ?? auth.user;
    final String uid = user?.uid ?? '';
    final bool firstLoad =
        (meetingProvider.loading && meetingProvider.meetings.isEmpty) ||
        (taskProvider.loading && taskProvider.items.isEmpty);
    final String? error =
        meetingProvider.error ??
        taskProvider.error ??
        (groupProvider.groups.isEmpty ? groupProvider.error : null);

    if (firstLoad &&
        meetingProvider.error == null &&
        taskProvider.error == null) {
      return const Scaffold(
        body: LoadingView(message: 'Loading your workspace…'),
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Row(
          children: <Widget>[
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.graphic_eq_rounded,
                color: Colors.white,
                size: 17,
              ),
            ),
            const SizedBox(width: 9),
            const Text('Meeting Minutes AI'),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Search meetings',
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.search),
            icon: const Icon(Icons.search_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16, left: 2),
            child: GestureDetector(
              onTap: () => Navigator.of(context).pushNamed(AppRoutes.profile),
              child: MemberAvatar(name: user?.displayName ?? 'You', size: 34),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          meetingProvider.reload();
          taskProvider.reload();
          groupProvider.reload();
          await Future<void>.delayed(const Duration(milliseconds: 500));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: <Widget>[
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: AppCard(
                  child: ErrorStateView(
                    title: 'Could not refresh your workspace',
                    message: error,
                    padding: EdgeInsets.zero,
                    onRetry: () {
                      meetingProvider.reload();
                      taskProvider.reload();
                      groupProvider.reload();
                    },
                  ),
                ),
              ),
            if (services.isSandbox)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: NoticeBanner(
                  title: 'Offline sandbox',
                  icon: Icons.science_outlined,
                  color: AppColors.warning,
                  background: AppColors.warningLight,
                  message:
                      services.bootMessage ??
                      'Firebase is not configured, so this build stores its data on the '
                          'device. AI transcription and Gemini analysis need the cloud backend.',
                ),
              ),
            Text(
              '${_greeting()}, ${TextHelpers.firstName(user?.displayName)}',
              style: const TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              groupProvider.groups.isEmpty
                  ? 'Create or join a group to start capturing meetings.'
                  : _subtitleFor(
                      meetingProvider.meetings,
                      taskProvider.myOutstanding.length,
                    ),
              style: const TextStyle(
                fontSize: 13.5,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: StatCard(
                    label: 'Meetings',
                    value: '${meetingProvider.meetings.length}',
                    icon: Icons.event_note_rounded,
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.meetings),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    label: 'Upcoming',
                    value:
                        '${DashboardStats.upcomingFrom(meetingProvider.meetings).length}',
                    icon: Icons.upcoming_rounded,
                    color: AppColors.info,
                    background: AppColors.infoLight,
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.meetings),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Builder(
              builder: (BuildContext context) {
                final DashboardStats stats = DashboardStats.from(
                  uid: uid,
                  meetings: meetingProvider.meetings,
                  actionItems: taskProvider.items,
                  groupCount: groupProvider.groups.length,
                );
                return Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: StatCard(
                            label: 'My open tasks',
                            value: '${stats.myOutstandingCount}',
                            icon: Icons.pending_actions_outlined,
                            color: AppColors.warning,
                            background: AppColors.warningLight,
                            caption:
                                '${stats.myOpenCount} open · ${stats.myInProgressCount} in progress',
                            onTap: () =>
                                Navigator.of(context)
                                    .pushNamed(AppRoutes.myTasks),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StatCard(
                            label: 'Completed',
                            value: '${stats.myCompletedCount}',
                            icon: Icons.task_alt_rounded,
                            color: AppColors.success,
                            background: AppColors.successLight,
                            caption: stats.myTotalCount == 0
                                ? 'No tasks assigned yet'
                                : 'of ${stats.myTotalCount} assigned to me',
                            onTap: () =>
                                Navigator.of(context)
                                    .pushNamed(AppRoutes.myTasks),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: StatCard(
                            label: 'Overdue',
                            value: '${stats.myOverdueCount}',
                            icon: Icons.error_outline_rounded,
                            color: AppColors.error,
                            background: AppColors.errorLight,
                            caption: stats.myDueSoonCount > 0
                                ? '${stats.myDueSoonCount} due in the next 7 days'
                                : 'Nothing due this week',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: StatCard(
                            label: 'Team completion',
                            value: '${stats.groupCompletionPercent}%',
                            icon: Icons.donut_large_rounded,
                            color: AppColors.primary,
                            caption: stats.groupTaskTotal == 0
                                ? 'No team tasks yet'
                                : '${stats.groupTaskCompleted}/${stats.groupTaskTotal} tasks done',
                            onTap: groupProvider.groups.isEmpty
                                ? null
                                : () => Navigator.of(context).pushNamed(
                                    AppRoutes.teamProgress,
                                    arguments: GroupRouteArgs(
                                      groupProvider.groups.first.id,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            const SectionHeader(title: 'Quick actions'),
            Row(
              children: <Widget>[
                Expanded(
                  child: _QuickAction(
                    icon: Icons.mic_none_rounded,
                    label: 'New meeting',
                    caption: groupProvider.groups.isEmpty
                        ? 'Create a group first'
                        : 'Record or schedule',
                    onTap: () => Navigator.of(context).pushNamed(
                      AppRoutes.createMeeting,
                      arguments: groupProvider.groups.isEmpty
                          ? null
                          : CreateMeetingArgs(
                              groupId: groupProvider.groups.first.id,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickAction(
                    icon: Icons.group_add_outlined,
                    label: 'New group',
                    caption: 'Invite your team',
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.createGroup),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            ..._upcoming(context, meetingProvider, taskProvider, groupProvider),
            ..._recent(context, meetingProvider, taskProvider),
            ..._tasks(context, taskProvider, groupProvider),
            if (groupProvider.groups.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 22),
                child: AppCard(
                  child: EmptyStateView(
                    icon: Icons.groups_2_outlined,
                    title: 'Welcome to your workspace',
                    message:
                        'Meetings live inside groups. Create a group for your team, or join '
                        'one with an invite code.',
                    actionLabel: 'Create a group',
                    onAction: () =>
                        Navigator.of(context).pushNamed(AppRoutes.createGroup),
                    compact: true,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _upcoming(
    BuildContext context,
    MeetingProvider meetingProvider,
    ActionItemProvider taskProvider,
    GroupProvider groupProvider,
  ) {
    final List<Meeting> upcoming = DashboardStats.upcomingFrom(
      meetingProvider.meetings,
    ).take(3).toList();
    return <Widget>[
      SectionHeader(
        title: 'Upcoming meetings',
        subtitle: upcoming.isEmpty
            ? null
            : 'Your next ${upcoming.length} on the calendar',
        actionLabel: upcoming.isEmpty ? null : 'See all',
        onAction: () => Navigator.of(context).pushNamed(AppRoutes.meetings),
      ),
      if (upcoming.isEmpty)
        AppCard(
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: AppColors.infoLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.event_available_outlined,
                  color: AppColors.info,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'No meetings scheduled. Create one and record it with your team.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        )
      else
        for (final Meeting meeting in upcoming)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: MeetingCard(
              meeting: meeting,
              actionItemCount: taskProvider.forMeeting(meeting.id).length,
              outstandingCount: taskProvider
                  .forMeeting(meeting.id)
                  .where((ActionItem i) => !i.isDone)
                  .length,
              onTap: () => Navigator.of(context).pushNamed(
                AppRoutes.meetingDetails,
                arguments: MeetingRouteArgs(
                  meetingId: meeting.id,
                  groupId: meeting.groupId,
                ),
              ),
            ),
          ),
      const SizedBox(height: 16),
    ];
  }

  List<Widget> _recent(
    BuildContext context,
    MeetingProvider meetingProvider,
    ActionItemProvider taskProvider,
  ) {
    final List<Meeting> recent = DashboardStats.recentFrom(
      meetingProvider.meetings,
    ).take(3).toList();
    if (recent.isEmpty) return const <Widget>[];
    return <Widget>[
      SectionHeader(
        title: 'Recent meetings',
        actionLabel: 'History',
        onAction: () =>
            Navigator.of(context).pushNamed(AppRoutes.meetingHistory),
      ),
      for (final Meeting meeting in recent)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: MeetingCard(
            meeting: meeting,
            actionItemCount: taskProvider.forMeeting(meeting.id).length,
            outstandingCount: taskProvider
                .forMeeting(meeting.id)
                .where((ActionItem i) => !i.isDone)
                .length,
            onTap: () => Navigator.of(context).pushNamed(
              AppRoutes.meetingDetails,
              arguments: MeetingRouteArgs(
                meetingId: meeting.id,
                groupId: meeting.groupId,
              ),
            ),
          ),
        ),
      const SizedBox(height: 16),
    ];
  }

  List<Widget> _tasks(
    BuildContext context,
    ActionItemProvider taskProvider,
    GroupProvider groupProvider,
  ) {
    final List<ActionItem> mine = taskProvider.myOutstanding.take(4).toList();
    return <Widget>[
      const SectionHeader(title: 'My action items'),
      if (mine.isEmpty)
        AppCard(
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: const BoxDecoration(
                  color: AppColors.successLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.task_alt_rounded,
                  color: AppColors.success,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'You are all caught up. New action items appear here after you confirm meeting minutes.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        )
      else
        for (final ActionItem item in mine)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ActionItemTile(
              item: item,
              showMeeting: true,
              onTap: () => Navigator.of(context)
                  .pushNamed(AppRoutes.actionItemDetails, arguments: item.id),
              onToggleDone: () async {
                final GroupRole? role = groupProvider.roleIn(item.groupId);
                final String? error = await taskProvider.updateStatus(
                  item: item,
                  status: item.isDone ? ActionStatus.open : ActionStatus.done,
                  role: role,
                );
                if (error != null && context.mounted) {
                  showAppSnackBar(context, error, isError: true);
                }
              },
            ),
          ),
    ];
  }

  static String _greeting() {
    final int hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  static String _subtitleFor(List<Meeting> meetings, int openTasks) {
    final Meeting? next = DashboardStats.upcomingFrom(meetings).isEmpty
        ? null
        : DashboardStats.upcomingFrom(meetings).first;
    if (next != null) {
      return 'Next up: ${next.title} · ${AppDate.dayMonthYear(next.scheduledAt)} at '
          '${AppDate.time(next.scheduledAt)}';
    }
    if (openTasks > 0) {
      return 'You have ${TextHelpers.pluralise(openTasks, 'action item')} waiting for you.';
    }
    return 'Your workspace is up to date.';
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.caption,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
