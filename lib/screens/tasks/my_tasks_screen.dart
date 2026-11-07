import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/text_helpers.dart';
import '../../models/action_item.dart';
import '../../models/group_member.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/group_provider.dart';
import '../../widgets/action_item_tile.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/state_views.dart';

enum _TaskFilter { all, open, inProgress, overdue, done }

/// The signed-in user's own action items across every group, with status
/// filters and inline completion.
class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen> {
  _TaskFilter _filter = _TaskFilter.all;

  List<ActionItem> _filtered(List<ActionItem> items) {
    switch (_filter) {
      case _TaskFilter.all:
        return items;
      case _TaskFilter.open:
        return items
            .where((ActionItem i) => i.status == ActionStatus.open)
            .toList();
      case _TaskFilter.inProgress:
        return items
            .where((ActionItem i) => i.status == ActionStatus.inProgress)
            .toList();
      case _TaskFilter.overdue:
        return items.where((ActionItem i) => i.isOverdue).toList();
      case _TaskFilter.done:
        return items.where((ActionItem i) => i.isDone).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ActionItemProvider tasks = context.watch<ActionItemProvider>();
    final GroupProvider groups = context.watch<GroupProvider>();
    final List<ActionItem> mine = tasks.myItems;
    final List<ActionItem> visible = _filtered(mine);

    final int outstanding = mine.where((ActionItem i) => !i.isDone).length;
    final int overdue = mine.where((ActionItem i) => i.isOverdue).length;
    final int completed = mine.where((ActionItem i) => i.isDone).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My tasks'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Search meetings',
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.search),
            icon: const Icon(Icons.search_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: tasks.loading && tasks.items.isEmpty
          ? const LoadingView(message: 'Loading your action items…')
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () async {
                tasks.reload();
                groups.reload();
                await Future<void>.delayed(const Duration(milliseconds: 500));
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: <Widget>[
                  if (tasks.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: AppCard(
                        child: ErrorStateView(
                          title: 'Could not refresh your tasks',
                          message: tasks.error!,
                          padding: EdgeInsets.zero,
                          onRetry: tasks.reload,
                        ),
                      ),
                    ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _Counter(
                          label: 'Outstanding',
                          value: '$outstanding',
                          icon: Icons.pending_actions_outlined,
                          color: AppColors.warning,
                          background: AppColors.warningLight,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _Counter(
                          label: 'Overdue',
                          value: '$overdue',
                          icon: Icons.error_outline_rounded,
                          color: AppColors.error,
                          background: AppColors.errorLight,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _Counter(
                          label: 'Completed',
                          value: '$completed',
                          icon: Icons.task_alt_rounded,
                          color: AppColors.success,
                          background: AppColors.successLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (final _TaskFilter filter in _TaskFilter.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(_label(filter)),
                              selected: _filter == filter,
                              onSelected: (_) =>
                                  setState(() => _filter = filter),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (mine.isEmpty)
                    EmptyStateView(
                      icon: Icons.checklist_rounded,
                      title: 'No tasks assigned to you',
                      message:
                          'Action items from confirmed meeting minutes are assigned to people '
                          'here. Ask a group admin to assign you work, or check your team\'s tasks.',
                    )
                  else if (visible.isEmpty)
                    EmptyStateView(
                      icon: Icons.filter_alt_off_outlined,
                      title: 'Nothing matches',
                      message: _emptyMessage(),
                      compact: true,
                    )
                  else
                    for (final ActionItem item in visible)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ActionItemTile(
                          item: item,
                          onTap: () => Navigator.of(context).pushNamed(
                            AppRoutes.actionItemDetails,
                            arguments: item.id,
                          ),
                          onToggleDone: () => _toggle(item),
                        ),
                      ),
                  if (visible.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        '${TextHelpers.pluralise(visible.length, 'task')} shown',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Future<void> _toggle(ActionItem item) async {
    final GroupRole? role = context.read<GroupProvider>().roleIn(item.groupId);
    final String? error = await context.read<ActionItemProvider>().updateStatus(
      item: item,
      status: item.isDone ? ActionStatus.open : ActionStatus.done,
      role: role,
    );
    if (!mounted) return;
    if (error != null) {
      showAppSnackBar(context, error, isError: true);
    } else {
      showAppSnackBar(
        context,
        item.isDone ? 'Task reopened.' : 'Task completed.',
      );
    }
  }

  String _emptyMessage() {
    switch (_filter) {
      case _TaskFilter.all:
        return 'You have no tasks yet.';
      case _TaskFilter.open:
        return 'You have no tasks that have not been started.';
      case _TaskFilter.inProgress:
        return 'You have no tasks in progress.';
      case _TaskFilter.overdue:
        return 'Nothing is overdue. Great work.';
      case _TaskFilter.done:
        return 'You have not completed any tasks yet.';
    }
  }

  static String _label(_TaskFilter filter) {
    switch (filter) {
      case _TaskFilter.all:
        return 'All';
      case _TaskFilter.open:
        return 'To do';
      case _TaskFilter.inProgress:
        return 'In progress';
      case _TaskFilter.overdue:
        return 'Overdue';
      case _TaskFilter.done:
        return 'Done';
    }
  }
}

class _Counter extends StatelessWidget {
  const _Counter({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
