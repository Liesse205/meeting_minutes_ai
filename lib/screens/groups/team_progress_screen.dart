import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/action_item.dart';
import '../../models/group.dart';
import '../../models/group_member.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/group_provider.dart';
import '../../widgets/action_item_tile.dart';
import '../../widgets/app_card.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/state_views.dart';
import '../../widgets/stat_card.dart';

/// Team progress dashboard built from the group's actual action items.
class TeamProgressScreen extends StatelessWidget {
  const TeamProgressScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context) {
    final GroupProvider groups = context.watch<GroupProvider>();
    final Group? group = groups.byId(groupId);
    final ActionItemProvider tasks = context.watch<ActionItemProvider>();

    if (group == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Team progress')),
        body: groups.loading
            ? const LoadingView(message: 'Loading group…')
            : ErrorStateView(
                title: 'Group unavailable',
                message: groups.error ?? 'This group is not available to you.',
                onRetry: groups.reload,
              ),
      );
    }

    final List<ActionItem> items = tasks.forGroup(group.id);
    final int total = items.length;
    final int completed = items.where((ActionItem item) => item.isDone).length;
    final int outstanding = total - completed;
    final int overdue = items.where((ActionItem item) => item.isOverdue).length;
    final double rate = total == 0 ? 0 : completed / total;

    return Scaffold(
      appBar: AppBar(title: const Text('Team progress')),
      body: tasks.loading && items.isEmpty
          ? const LoadingView(message: 'Calculating progress…')
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              children: <Widget>[
                Text(
                  group.name,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Live from confirmed action items across every meeting.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Text(
                            '${(rate * 100).round()}%',
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                              letterSpacing: -1,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: Text(
                              'complete',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          const Spacer(),
                          TagChip(
                            label: total == 0
                                ? 'No tasks'
                                : '$completed of $total done',
                            dense: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(100),
                        child: LinearProgressIndicator(
                          value: rate,
                          minHeight: 9,
                          backgroundColor: AppColors.surfaceMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          _legend(AppColors.success, 'Done', completed),
                          const SizedBox(width: 16),
                          _legend(AppColors.info, 'Outstanding', outstanding),
                          const SizedBox(width: 16),
                          _legend(AppColors.error, 'Overdue', overdue),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: StatCard(
                        label: 'Total tasks',
                        value: '$total',
                        icon: Icons.checklist_rounded,
                        color: AppColors.textPrimary,
                        background: AppColors.surfaceMuted,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatCard(
                        label: 'Completed',
                        value: '$completed',
                        icon: Icons.task_alt_rounded,
                        color: AppColors.success,
                        background: AppColors.successLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: StatCard(
                        label: 'Outstanding',
                        value: '$outstanding',
                        icon: Icons.pending_actions_outlined,
                        color: AppColors.info,
                        background: AppColors.infoLight,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatCard(
                        label: 'Overdue',
                        value: '$overdue',
                        icon: Icons.error_outline_rounded,
                        color: AppColors.error,
                        background: AppColors.errorLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const SectionHeader(title: 'By member'),
                StreamBuilder<List<GroupMember>>(
                  stream: groups.watchMembers(group.id),
                  builder:
                      (
                        BuildContext context,
                        AsyncSnapshot<List<GroupMember>> snapshot,
                      ) {
                        if (snapshot.connectionState ==
                                ConnectionState.waiting &&
                            !snapshot.hasData) {
                          return const LoadingView(
                            message: 'Loading members…',
                            padding: EdgeInsets.all(16),
                          );
                        }
                        final List<GroupMember> members =
                            snapshot.data ?? const <GroupMember>[];
                        if (members.isEmpty) {
                          return const AppCard(
                            child: Text(
                              'No member records are available for this group.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          );
                        }
                        return AppCard(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: <Widget>[
                              for (
                                int i = 0;
                                i < members.length;
                                i++
                              ) ...<Widget>[
                                _memberRow(members[i], items),
                                if (i != members.length - 1)
                                  const Divider(height: 1, indent: 60),
                              ],
                            ],
                          ),
                        );
                      },
                ),
                if (overdue > 0) ...<Widget>[
                  const SizedBox(height: 22),
                  SectionHeader(
                    title: 'Overdue work',
                    subtitle:
                        '$overdue task${overdue == 1 ? '' : 's'} need attention',
                  ),
                  for (final ActionItem item in items.where(
                    (ActionItem item) => item.isOverdue,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ActionItemTile(
                        item: item,
                        onTap: () =>
                            Navigator.of(context)
                                .pushNamed('/task', arguments: item.id),
                      ),
                    ),
                ],
                if (total == 0)
                  const Padding(
                    padding: EdgeInsets.only(top: 20),
                    child: EmptyStateView(
                      compact: true,
                      icon: Icons.insights_outlined,
                      title: 'No confirmed tasks yet',
                      message:
                          'Once this group confirms meeting minutes, its action items and '
                          'their completion rate appear here.',
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _legend(Color color, String label, int value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label $value',
          style: const TextStyle(
            fontSize: 11.5,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _memberRow(GroupMember member, List<ActionItem> items) {
    final List<ActionItem> owned = items
        .where((ActionItem item) => item.ownerId == member.userId)
        .toList();
    final List<ActionItem> done = owned
        .where((ActionItem item) => item.isDone)
        .toList();
    final double rate = owned.isEmpty ? 0 : done.length / owned.length;
    return ListTile(
      leading: MemberAvatar(name: member.name, size: 34),
      title: Text(
        member.name,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(100),
          child: LinearProgressIndicator(
            value: rate,
            minHeight: 4,
            backgroundColor: AppColors.surfaceMuted,
          ),
        ),
      ),
      trailing: Text(
        '${done.length}/${owned.length}',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
