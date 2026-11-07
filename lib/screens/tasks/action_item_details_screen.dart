import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/pickers.dart';
import '../../models/action_item.dart';
import '../../models/group_member.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/group_provider.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/member_picker.dart';
import '../../widgets/state_views.dart';

/// Full detail for one action item, with permission-aware status changes and
/// admin-only edits to the description, owner and deadline.
class ActionItemDetailsScreen extends StatefulWidget {
  const ActionItemDetailsScreen({super.key, required this.itemId});

  final String itemId;

  @override
  State<ActionItemDetailsScreen> createState() =>
      _ActionItemDetailsScreenState();
}

class _ActionItemDetailsScreenState extends State<ActionItemDetailsScreen> {
  List<GroupMember> _members = const <GroupMember>[];
  String? _membersGroupId;
  bool _deleting = false;

  void _ensureMembers(String groupId) {
    if (_membersGroupId == groupId) return;
    _membersGroupId = groupId;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final List<GroupMember> members = await context
          .read<GroupProvider>()
          .membersOf(groupId);
      if (mounted) setState(() => _members = members);
    });
  }

  ActionItem? _find(ActionItemProvider provider) {
    for (final ActionItem item in provider.items) {
      if (item.id == widget.itemId) return item;
    }
    return null;
  }

  Future<void> _changeStatus(ActionItem item, ActionStatus status) async {
    final String? error = await context.read<ActionItemProvider>().updateStatus(
      item: item,
      status: status,
      role: context.read<GroupProvider>().roleIn(item.groupId),
    );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error ?? 'Status updated to ${status.label}.',
      isError: error != null,
    );
  }

  Future<void> _editDescription(ActionItem item) async {
    final String? result = await showTextPromptDialog(
      context,
      title: 'Edit task',
      initialValue: item.description,
      hint: 'What needs to be done?',
      maxLines: 3,
    );
    if (result == null || !mounted) return;
    final String? error = await context
        .read<ActionItemProvider>()
        .updateDetails(
          item: item,
          role: context.read<GroupProvider>().roleIn(item.groupId),
          description: result,
        );
    if (!mounted) return;
    showAppSnackBar(context, error ?? 'Task updated.', isError: error != null);
  }

  Future<void> _assignOwner(ActionItem item) async {
    final OwnerChoice? choice = await showMemberPicker(
      context,
      members: _members,
      selectedId: item.ownerId,
    );
    if (choice == null || !mounted) return;
    final String? error = await context
        .read<ActionItemProvider>()
        .updateDetails(
          item: item,
          role: context.read<GroupProvider>().roleIn(item.groupId),
          ownerId: choice.userId,
          ownerName: choice.member?.name,
          clearOwner: choice.userId == null,
        );
    if (!mounted) return;
    showAppSnackBar(context, error ?? 'Owner updated.', isError: error != null);
  }

  Future<void> _pickDeadline(ActionItem item) async {
    final DateTime now = DateTime.now();
    final DateTime? due = await pickDate(
      context,
      initial: item.dueDate ?? now.add(const Duration(days: 7)),
      first: DateTime(now.year - 1),
      last: DateTime(now.year + 5),
      helpText: 'Deadline',
    );
    if (due == null || !mounted) return;
    final String? error = await context
        .read<ActionItemProvider>()
        .updateDetails(
          item: item,
          role: context.read<GroupProvider>().roleIn(item.groupId),
          dueDate: due,
        );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error ?? 'Deadline updated.',
      isError: error != null,
    );
  }

  Future<void> _clearDeadline(ActionItem item) async {
    final String? error = await context
        .read<ActionItemProvider>()
        .updateDetails(
          item: item,
          role: context.read<GroupProvider>().roleIn(item.groupId),
          clearDueDate: true,
        );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error ?? 'Deadline removed.',
      isError: error != null,
    );
  }

  Future<void> _delete(ActionItem item) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Delete this action item?',
      message: 'It will be removed for everyone in the group. This cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final String? error = await context.read<ActionItemProvider>().deleteItem(
      item: item,
      role: context.read<GroupProvider>().roleIn(item.groupId),
    );
    if (!mounted) return;
    setState(() => _deleting = false);
    if (error != null) {
      showAppSnackBar(context, error, isError: true);
      return;
    }
    showAppSnackBar(context, 'Action item deleted.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ActionItemProvider tasks = context.watch<ActionItemProvider>();
    final GroupProvider groups = context.watch<GroupProvider>();
    final ActionItem? item = _find(tasks);

    if (item == null) {
      if (tasks.loading) {
        return const Scaffold(body: LoadingView(message: 'Loading task…'));
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Action item')),
        body: const EmptyStateView(
          icon: Icons.task_alt_rounded,
          title: 'Task not found',
          message:
              'It may have been deleted, or your group membership changed.',
        ),
      );
    }
    _ensureMembers(item.groupId);

    final GroupRole? role = groups.roleIn(item.groupId);
    final String uid = tasks.uid ?? '';
    final bool canChange = ActionItemPermissions.canChangeStatus(
      item,
      uid: uid,
      role: role,
    );
    final bool canEdit = ActionItemPermissions.canEditDetails(
      item,
      uid: uid,
      role: role,
    );
    final bool canDelete = ActionItemPermissions.canDelete(
      item,
      uid: uid,
      role: role,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Action item'),
        actions: <Widget>[
          if (canEdit || canDelete)
            PopupMenuButton<String>(
              tooltip: 'Task options',
              enabled: !_deleting,
              onSelected: (String value) {
                switch (value) {
                  case 'edit':
                    _editDescription(item);
                  case 'delete':
                    _delete(item);
                }
              },
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                if (canEdit)
                  const PopupMenuItem<String>(
                    value: 'edit',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit description'),
                    ),
                  ),
                if (canDelete)
                  const PopupMenuItem<String>(
                    value: 'delete',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_outline,
                        color: AppColors.error,
                      ),
                      title: Text(
                        'Delete task',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              ActionStatusChip(status: item.status),
              if (item.isOverdue)
                const TagChip(
                  label: 'Overdue',
                  icon: Icons.error_outline_rounded,
                  color: AppColors.error,
                  background: AppColors.errorLight,
                ),
              if (item.source == ActionSource.ai)
                const TagChip(
                  label: 'From AI minutes',
                  icon: Icons.auto_awesome_rounded,
                  color: AppColors.primary,
                  background: AppColors.primaryLight,
                ),
              if (item.isUnassigned)
                const TagChip(
                  label: 'Unassigned',
                  icon: Icons.person_off_outlined,
                  color: AppColors.warning,
                  background: AppColors.warningLight,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.description,
            style: TextStyle(
              fontSize: 22,
              height: 1.3,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              decoration: item.isDone ? TextDecoration.lineThrough : null,
              color: item.isDone
                  ? AppColors.textSecondary
                  : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 18),
          AppCard(
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SizedBox(
                      width: 92,
                      child: Text(
                        'Owner',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: canEdit ? () => _assignOwner(item) : null,
                        child: Row(
                          children: <Widget>[
                            MemberAvatar(name: item.ownerLabel, size: 24),
                            const SizedBox(width: 8),
                            Text(
                              item.ownerLabel,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (canEdit) ...<Widget>[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.edit_outlined,
                                size: 14,
                                color: AppColors.textTertiary,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 92,
                      child: Text(
                        'Deadline',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: canEdit ? () => _pickDeadline(item) : null,
                        child: Text(
                          item.dueDate == null
                              ? 'No deadline'
                              : '${AppDate.dayMonthYear(item.dueDate)} · ${AppDate.dueLabel(item.dueDate)}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: item.isOverdue
                                ? AppColors.error
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (canEdit)
                      IconButton(
                        tooltip: 'Change deadline',
                        onPressed: () => _pickDeadline(item),
                        icon: const Icon(Icons.event_outlined, size: 18),
                      ),
                    if (canEdit && item.dueDate != null)
                      IconButton(
                        tooltip: 'Clear deadline',
                        onPressed: () => _clearDeadline(item),
                        icon: const Icon(Icons.clear_rounded, size: 18),
                      ),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 92,
                      child: Text(
                        'Group',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        item.groupName.isEmpty ? '—' : item.groupName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                if (item.meetingId.isNotEmpty) ...<Widget>[
                  const Divider(height: 20),
                  InkWell(
                    onTap: () => Navigator.of(context).pushNamed(
                      AppRoutes.meetingDetails,
                      arguments: MeetingRouteArgs(
                        meetingId: item.meetingId,
                        groupId: item.groupId,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        const SizedBox(
                          width: 92,
                          child: Text(
                            'Meeting',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            item.meetingTitle.isEmpty
                                ? 'Open meeting'
                                : item.meetingTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.textTertiary,
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 20),
                Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 92,
                      child: Text(
                        'Created',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '${AppDate.dayMonthYear(item.createdAt)} · '
                        '${AppDate.relative(item.createdAt)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                if (item.completedAt != null) ...<Widget>[
                  const Divider(height: 20),
                  Row(
                    children: <Widget>[
                      const SizedBox(
                        width: 92,
                        child: Text(
                          'Completed',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          AppDate.dateTime(item.completedAt),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Status',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            canChange
                ? 'Tell your team where this task stands.'
                : 'Only the owner or a group admin can change this status.',
            style: const TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          StatusSelector(
            status: item.status,
            enabled: canChange,
            onChanged: (ActionStatus status) => _changeStatus(item, status),
          ),
          if (!canChange && item.isUnassigned) ...<Widget>[
            const SizedBox(height: 12),
            const NoticeBanner(
              icon: Icons.info_outline_rounded,
              message: 'This task has no owner yet. A group admin can assign it to a member.',
            ),
          ],
          const SizedBox(height: 20),
          if (canEdit)
            OutlinedButton.icon(
              onPressed: () => _editDescription(item),
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: const Text('Edit description'),
            ),
          const SizedBox(height: 18),
          const SectionHeader(title: 'Activity'),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _activity('Created', AppDate.relative(item.createdAt)),
                if (item.confirmed)
                  _activity('Confirmed in the minutes', 'Yes'),
                _activity('Last update', AppDate.relative(item.updatedAt)),
                if (item.meetingDate != null)
                  _activity(
                    'Meeting date',
                    AppDate.dayMonthYear(item.meetingDate),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _activity(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
