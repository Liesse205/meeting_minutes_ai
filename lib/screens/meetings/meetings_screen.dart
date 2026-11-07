import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../models/action_item.dart';
import '../../models/dashboard_stats.dart';
import '../../models/group.dart';
import '../../models/meeting.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../widgets/app_card.dart';
import '../../widgets/meeting_card.dart';
import '../../widgets/state_views.dart';

enum _MeetingFilter { all, upcoming, needsReview, completed }

/// All meetings the signed-in user can access, with status filters.
class MeetingsScreen extends StatefulWidget {
  const MeetingsScreen({super.key});

  @override
  State<MeetingsScreen> createState() => _MeetingsScreenState();
}

class _MeetingsScreenState extends State<MeetingsScreen> {
  _MeetingFilter _filter = _MeetingFilter.all;

  @override
  Widget build(BuildContext context) {
    final MeetingProvider meetingProvider = context.watch<MeetingProvider>();
    final GroupProvider groupProvider = context.watch<GroupProvider>();
    final ActionItemProvider taskProvider = context.watch<ActionItemProvider>();

    final List<Meeting> all = meetingProvider.meetings;
    final Map<_MeetingFilter, List<Meeting>> filtered =
        <_MeetingFilter, List<Meeting>>{
          _MeetingFilter.all: all,
          _MeetingFilter.upcoming: DashboardStats.upcomingFrom(all),
          _MeetingFilter.needsReview: all
              .where((Meeting m) => m.needsReview)
              .toList(),
          _MeetingFilter.completed: all
              .where((Meeting m) => m.isCompleted)
              .toList(),
        };
    final List<Meeting> visible = filtered[_filter] ?? const <Meeting>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Meetings'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Search meetings',
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.search),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Meeting history',
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.meetingHistory),
            icon: const Icon(Icons.history_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _startMeeting(context, groupProvider),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New meeting'),
      ),
      body: _body(
        context,
        meetingProvider: meetingProvider,
        groupProvider: groupProvider,
        taskProvider: taskProvider,
        filtered: filtered,
        visible: visible,
      ),
    );
  }

  Widget _body(
    BuildContext context, {
    required MeetingProvider meetingProvider,
    required GroupProvider groupProvider,
    required ActionItemProvider taskProvider,
    required Map<_MeetingFilter, List<Meeting>> filtered,
    required List<Meeting> visible,
  }) {
    if (meetingProvider.loading && meetingProvider.meetings.isEmpty) {
      return const LoadingView(message: 'Loading meetings…');
    }
    if (meetingProvider.error != null && meetingProvider.meetings.isEmpty) {
      return ErrorStateView(
        title: 'Meetings could not be loaded',
        message: meetingProvider.error!,
        onRetry: meetingProvider.reload,
      );
    }

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        meetingProvider.reload();
        taskProvider.reload();
        await Future<void>.delayed(const Duration(milliseconds: 500));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
        children: <Widget>[
          if (groupProvider.groups.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: NoticeBanner(
                title: 'No group yet',
                icon: Icons.groups_2_outlined,
                message:
                    'Meetings belong to a group. Create one first so your team can '
                    'access the minutes and action items.',
                actionLabel: 'Create a group',
                onAction: () =>
                    Navigator.of(context).pushNamed(AppRoutes.createGroup),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (final _MeetingFilter filter in _MeetingFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        '${_label(filter)} (${filtered[filter]?.length ?? 0})',
                      ),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: _emptyFor(context, filtered, groupProvider),
            )
          else
            for (final Meeting meeting in visible)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: MeetingCard(
                  meeting: meeting,
                  actionItemCount: taskProvider.forMeeting(meeting.id).length,
                  outstandingCount: taskProvider
                      .forMeeting(meeting.id)
                      .where((ActionItem item) => !item.isDone)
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
        ],
      ),
    );
  }

  Widget _emptyFor(
    BuildContext context,
    Map<_MeetingFilter, List<Meeting>> filtered,
    GroupProvider groupProvider,
  ) {
    if (groupProvider.groups.isEmpty) {
      return EmptyStateView(
        icon: Icons.groups_2_outlined,
        title: 'Start with a group',
        message: 'Create a group, invite your team, then schedule your first recorded meeting.',
        actionLabel: 'Create a group',
        onAction: () => Navigator.of(context).pushNamed(AppRoutes.createGroup),
      );
    }
    if ((filtered[_MeetingFilter.all] ?? const <Meeting>[]).isEmpty) {
      return EmptyStateView(
        icon: Icons.event_note_outlined,
        title: 'No meetings yet',
        message:
            'Schedule a meeting, record it with one tap, and let AI draft the minutes '
            'for your team to review.',
        actionLabel: 'New meeting',
        onAction: () => _startMeeting(context, groupProvider),
      );
    }
    switch (_filter) {
      case _MeetingFilter.upcoming:
        return const EmptyStateView(
          icon: Icons.event_available_outlined,
          title: 'Nothing scheduled',
          message: 'You have no upcoming meetings. Create one to get started.',
          compact: true,
        );
      case _MeetingFilter.needsReview:
        return const EmptyStateView(
          icon: Icons.rate_review_outlined,
          title: 'No minutes to review',
          message:
              'When a recording finishes processing, its AI draft appears here for you '
              'to check before confirming.',
          compact: true,
        );
      case _MeetingFilter.completed:
        return const EmptyStateView(
          icon: Icons.task_alt_rounded,
          title: 'No completed meetings',
          message: 'Meetings move here after their minutes are confirmed.',
          compact: true,
        );
      case _MeetingFilter.all:
        return const EmptyStateView(
          icon: Icons.event_note_outlined,
          title: 'No meetings match this filter',
          message: 'Try a different filter or create a new meeting.',
          compact: true,
        );
    }
  }

  void _startMeeting(BuildContext context, GroupProvider groups) {
    if (groups.groups.isEmpty) {
      Navigator.of(context).pushNamed(AppRoutes.createGroup);
      return;
    }
    final Group? initial = groups.groups.length == 1
        ? groups.groups.first
        : null;
    Navigator.of(context).pushNamed(
      AppRoutes.createMeeting,
      arguments: CreateMeetingArgs(groupId: initial?.id),
    );
  }

  static String _label(_MeetingFilter filter) {
    switch (filter) {
      case _MeetingFilter.all:
        return 'All';
      case _MeetingFilter.upcoming:
        return 'Upcoming';
      case _MeetingFilter.needsReview:
        return 'Needs review';
      case _MeetingFilter.completed:
        return 'Completed';
    }
  }
}
