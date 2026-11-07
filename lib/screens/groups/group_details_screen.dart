import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../models/action_item.dart';
import '../../models/group.dart';
import '../../models/group_member.dart';
import '../../models/meeting.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/meeting_card.dart';
import '../../widgets/state_views.dart';

class GroupDetailsScreen extends StatefulWidget {
  const GroupDetailsScreen({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupDetailsScreen> createState() => _GroupDetailsScreenState();
}

class _GroupDetailsScreenState extends State<GroupDetailsScreen> {
  Future<void> _copyInviteCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      showAppSnackBar(context, 'Invite code copied to the clipboard.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final GroupProvider groups = context.watch<GroupProvider>();
    final Group? group = groups.byId(widget.groupId);
    final MeetingProvider meetings = context.watch<MeetingProvider>();
    final ActionItemProvider tasks = context.watch<ActionItemProvider>();

    if (group == null) {
      if (groups.loading) {
        return const Scaffold(body: LoadingView(message: 'Loading group…'));
      }
      return Scaffold(
        appBar: AppBar(title: const Text('Group')),
        body: ErrorStateView(
          title: 'Group unavailable',
          message:
              groups.error ??
              'This group no longer exists, or your membership was removed. '
                  'Ask an admin to invite you again.',
          onRetry: groups.reload,
        ),
      );
    }

    final GroupRole? role = groups.roleIn(group.id);
    final bool canManage = role?.canManageGroup ?? false;
    final List<Meeting> groupMeetings = meetings.forGroup(group.id);
    final List<ActionItem> groupTasks = tasks.forGroup(group.id);
    final int openTasks = groupTasks
        .where((ActionItem item) => !item.isDone)
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Group'),
        actions: <Widget>[
          if (canManage)
            PopupMenuButton<String>(
              tooltip: 'Group options',
              onSelected: (String value) => _onMenu(value, group, role),
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                const PopupMenuItem<String>(
                  value: 'edit',
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Edit group'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'progress',
                  child: ListTile(
                    leading: Icon(Icons.insights_outlined),
                    title: Text('Team progress'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (role?.canDeleteGroup ?? false)
                  const PopupMenuItem<String>(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(
                        Icons.delete_outline,
                        color: AppColors.error,
                      ),
                      title: Text(
                        'Delete group',
                        style: TextStyle(color: AppColors.error),
                      ),
                      contentPadding: EdgeInsets.zero,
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
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        group.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    if (role != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          role.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                if (group.description.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    group.description,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.86),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    _whiteMeta(
                      Icons.people_alt_outlined,
                      '${group.memberCount} members',
                    ),
                    const SizedBox(width: 14),
                    _whiteMeta(
                      Icons.event_note_outlined,
                      '${groupMeetings.length} meetings',
                    ),
                    const SizedBox(width: 14),
                    _whiteMeta(Icons.checklist_rounded, '$openTasks open'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (canManage)
            AppCard(
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.vpn_key_outlined,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Invite code',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          group.inviteCode,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy invite code',
                    onPressed: () => _copyInviteCode(group.inviteCode),
                    icon: const Icon(Icons.copy_rounded, size: 19),
                  ),
                ],
              ),
            )
          else
            AppCard(
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Ask a group admin for the invite code to add teammates.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: AppButton(
                  label: 'New meeting',
                  icon: Icons.mic_none_rounded,
                  compact: true,
                  onPressed: () => Navigator.of(context).pushNamed(
                    AppRoutes.createMeeting,
                    arguments: CreateMeetingArgs(groupId: group.id),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  label: 'Progress',
                  icon: Icons.insights_outlined,
                  variant: AppButtonVariant.outline,
                  compact: true,
                  onPressed: () => Navigator.of(context).pushNamed(
                    AppRoutes.teamProgress,
                    arguments: GroupRouteArgs(group.id),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Members',
            subtitle: '${group.memberCount} people can see this group',
            actionLabel: canManage ? 'Add' : null,
            onAction: canManage ? () => _showAddMember(group) : null,
          ),
          StreamBuilder<List<GroupMember>>(
            stream: groups.watchMembers(group.id),
            builder:
                (
                  BuildContext context,
                  AsyncSnapshot<List<GroupMember>> snapshot,
                ) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Padding(
                      padding: EdgeInsets.all(16),
                      child: LoadingView(
                        message: 'Loading members…',
                        padding: EdgeInsets.zero,
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    return AppCard(
                      child: Text(
                        'Members could not be loaded: ${snapshot.error}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.error,
                        ),
                      ),
                    );
                  }
                  final List<GroupMember> members =
                      snapshot.data ?? const <GroupMember>[];
                  if (members.isEmpty) {
                    return const AppCard(
                      child: Text(
                        'No member records yet. Add teammates by email or share the invite code.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                    );
                  }
                  return AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: <Widget>[
                        for (int i = 0; i < members.length; i++) ...<Widget>[
                          _memberTile(group, members[i], role),
                          if (i != members.length - 1) const Divider(height: 1),
                        ],
                      ],
                    ),
                  );
                },
          ),
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Meetings',
            subtitle: 'Recorded and scheduled meetings for this group',
            actionLabel: 'History',
            onAction: () =>
                Navigator.of(context).pushNamed(AppRoutes.meetingHistory),
          ),
          if (groupMeetings.isEmpty)
            const EmptyStateView(
              compact: true,
              icon: Icons.event_note_outlined,
              title: 'No meetings yet',
              message:
                  'Start with a short stand-up or planning session. '
                  'Unfinished tasks will carry into the next meeting automatically.',
            )
          else
            for (final Meeting meeting in groupMeetings)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: MeetingCard(
                  meeting: meeting,
                  showGroup: false,
                  actionItemCount: tasks.forMeeting(meeting.id).length,
                  outstandingCount: tasks
                      .forMeeting(meeting.id)
                      .where((ActionItem item) => !item.isDone)
                      .length,
                  onTap: () => Navigator.of(context).pushNamed(
                    AppRoutes.meetingDetails,
                    arguments: MeetingRouteArgs(
                      meetingId: meeting.id,
                      groupId: group.id,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _whiteMeta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 13, color: Colors.white.withValues(alpha: 0.8)),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            color: Colors.white.withValues(alpha: 0.9),
          ),
        ),
      ],
    );
  }

  Widget _memberTile(Group group, GroupMember member, GroupRole? myRole) {
    final bool isMe = member.userId == context.read<GroupProvider>().uid;
    final bool canPromote = myRole?.canAssignRoles ?? false;
    final bool canRemove =
        (myRole?.canManageGroup ?? false) && !member.isOwner && !isMe;

    return ListTile(
      leading: MemberAvatar(name: member.name),
      title: Text(
        isMe ? '${member.name} (you)' : member.name,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        member.email,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11.5),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          RoleBadge(role: member.role),
          if (canPromote || canRemove)
            PopupMenuButton<String>(
              tooltip: 'Member options',
              icon: const Icon(Icons.more_vert_rounded, size: 18),
              onSelected: (String value) => _onMemberMenu(value, group, member),
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                if (canPromote && member.role == GroupRole.member)
                  const PopupMenuItem<String>(
                    value: 'promote',
                    child: Text('Make admin'),
                  ),
                if (canPromote && member.role == GroupRole.admin)
                  const PopupMenuItem<String>(
                    value: 'demote',
                    child: Text('Make member'),
                  ),
                if (canRemove)
                  const PopupMenuItem<String>(
                    value: 'remove',
                    child: Text(
                      'Remove from group',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ),
              ],
            )
          else
            const SizedBox(width: 4),
        ],
      ),
    );
  }

  Future<void> _onMenu(String value, Group group, GroupRole? role) async {
    switch (value) {
      case 'edit':
        await _showEditGroup(group);
      case 'progress':
        if (!mounted) return;
        Navigator.of(context).pushNamed(
          AppRoutes.teamProgress,
          arguments: GroupRouteArgs(group.id),
        );
      case 'delete':
        await _deleteGroup(group);
    }
  }

  Future<void> _onMemberMenu(
    String value,
    Group group,
    GroupMember member,
  ) async {
    final GroupProvider provider = context.read<GroupProvider>();
    if (value == 'promote' || value == 'demote') {
      final String? error = await provider.changeRole(
        group: group,
        memberId: member.userId,
        role: value == 'promote' ? GroupRole.admin : GroupRole.member,
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        error ??
            (value == 'promote'
                ? '${member.name} is now an admin.'
                : '${member.name} is now a member.'),
        isError: error != null,
      );
      return;
    }
    if (value == 'remove') {
      final bool confirmed = await showConfirmDialog(
        context,
        title: 'Remove member?',
        message:
            '${member.name} will immediately lose access to this group\'s meetings and tasks.',
        confirmLabel: 'Remove',
        destructive: true,
        icon: Icons.person_remove_outlined,
      );
      if (!confirmed || !mounted) return;
      final String? error = await provider.removeMember(
        group: group,
        memberId: member.userId,
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        error ?? '${member.name} was removed.',
        isError: error != null,
      );
    }
  }

  Future<void> _showAddMember(Group group) async {
    final GroupProvider provider = context.read<GroupProvider>();
    final TextEditingController controller = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    bool busy = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => StatefulBuilder(
        builder:
            (
              BuildContext sheetContext,
              void Function(void Function()) setState,
            ) {
              Future<void> submit() async {
                if (!(formKey.currentState?.validate() ?? false)) return;
                setState(() => busy = true);
                final String? error = await provider.addMemberByEmail(
                  group: group,
                  email: controller.text.trim(),
                );
                if (!sheetContext.mounted) return;
                setState(() => busy = false);
                if (error == null) {
                  Navigator.of(sheetContext).pop();
                  if (mounted) {
                    showAppSnackBar(context, 'Member added to ${group.name}.');
                  }
                } else {
                  showAppSnackBar(sheetContext, error, isError: true);
                }
              }

              return Padding(
                padding: EdgeInsets.fromLTRB(
                  22,
                  6,
                  22,
                  MediaQuery.viewInsetsOf(sheetContext).bottom + 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'Add a teammate',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'They need an existing Meeting Minutes AI account.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Form(
                      key: formKey,
                      child: AppTextField(
                        controller: controller,
                        label: 'Email address',
                        hint: 'teammate@company.com',
                        prefixIcon: Icons.mail_outline_rounded,
                        keyboardType: TextInputType.emailAddress,
                        textCapitalization: TextCapitalization.none,
                        validator: (String? value) {
                          final String text = (value ?? '').trim();
                          if (text.isEmpty) return 'Enter their email address';
                          if (!text.contains('@') || !text.contains('.')) {
                            return 'Enter a valid email address';
                          }
                          return null;
                        },
                        onSubmitted: (_) => submit(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    AppButton(
                      label: 'Add member',
                      icon: Icons.person_add_alt_1_outlined,
                      loading: busy,
                      onPressed: submit,
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.vpn_key_outlined,
                            size: 16,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Or share the invite code ${group.inviteCode}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _copyInviteCode(group.inviteCode),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              minimumSize: const Size(0, 32),
                            ),
                            child: const Text(
                              'Copy',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
      ),
    );
    controller.dispose();
  }

  Future<void> _showEditGroup(Group group) async {
    final GroupProvider provider = context.read<GroupProvider>();
    final TextEditingController name = TextEditingController(text: group.name);
    final TextEditingController description = TextEditingController(
      text: group.description,
    );
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();

    final bool? save = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Edit group'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppTextField(
                controller: name,
                label: 'Group name',
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                validator: (String? value) {
                  final String text = (value ?? '').trim();
                  if (text.length < 3) {
                    return 'Group name must be at least 3 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: description,
                label: 'Description',
                maxLines: 3,
                maxLength: 240,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (save == true) {
      final String? error = await provider.updateGroup(
        group: group,
        name: name.text.trim(),
        description: description.text.trim(),
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        error ?? 'Group updated.',
        isError: error != null,
      );
    }
    name.dispose();
    description.dispose();
  }

  Future<void> _deleteGroup(Group group) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Delete ${group.name}?',
      message:
          'This removes the group for everyone. Meetings, transcripts, decisions and action '
          'items stay in the database but will no longer be reachable from the app.',
      confirmLabel: 'Delete group',
      destructive: true,
      icon: Icons.delete_outline,
    );
    if (!confirmed || !mounted) return;

    final String? error = await context.read<GroupProvider>().deleteGroup(
      group,
    );
    if (!mounted) return;
    if (error != null) {
      showAppSnackBar(context, error, isError: true);
      return;
    }
    showAppSnackBar(context, 'Group deleted.');
    Navigator.of(context).pop();
  }
}
