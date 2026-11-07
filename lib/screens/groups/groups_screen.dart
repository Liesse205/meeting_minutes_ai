import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/action_item.dart';
import '../../models/group.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/group_card.dart';
import '../../widgets/state_views.dart';

class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final GroupProvider groups = context.watch<GroupProvider>();
    final MeetingProvider meetings = context.watch<MeetingProvider>();
    final ActionItemProvider tasks = context.watch<ActionItemProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Groups'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Join with an invite code',
            onPressed: () => _showJoinDialog(context),
            icon: const Icon(Icons.group_add_outlined),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).pushNamed(AppRoutes.createGroup),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New group'),
      ),
      body: Builder(
        builder: (BuildContext context) {
          if (groups.loading && groups.groups.isEmpty) {
            return const LoadingView(message: 'Loading your groups…');
          }
          if (groups.error != null && groups.groups.isEmpty) {
            return ErrorStateView(
              message: groups.error!,
              onRetry: groups.reload,
            );
          }
          if (groups.groups.isEmpty) {
            return EmptyStateView(
              icon: Icons.groups_2_outlined,
              title: 'No groups yet',
              message:
                  'Groups keep each team\'s meetings, decisions and action items private. '
                  'Create your first group or join one with an invite code.',
              actionLabel: 'Create a group',
              onAction: () =>
                  Navigator.of(context).pushNamed(AppRoutes.createGroup),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {
              groups.reload();
              meetings.reload();
              tasks.reload();
              await Future<void>.delayed(const Duration(milliseconds: 500));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 100),
              children: <Widget>[
                Text(
                  'You are a member of ${groups.groups.length} '
                  '${groups.groups.length == 1 ? 'group' : 'groups'}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final Group group in groups.groups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GroupCard(
                      group: group,
                      role: groups.roleIn(group.id),
                      meetingCount: meetings.forGroup(group.id).length,
                      openTaskCount: tasks
                          .forGroup(group.id)
                          .where((ActionItem item) => !item.isDone)
                          .length,
                      onTap: () => Navigator.of(context).pushNamed(
                        AppRoutes.groupDetails,
                        arguments: GroupRouteArgs(group.id),
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                AppButton(
                  label: 'Join a group with a code',
                  icon: Icons.vpn_key_outlined,
                  variant: AppButtonVariant.outline,
                  onPressed: () => _showJoinDialog(context),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showJoinDialog(BuildContext context) async {
    final GroupProvider provider = context.read<GroupProvider>();
    final TextEditingController controller = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    bool busy = false;

    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder:
            (
              BuildContext dialogContext,
              void Function(void Function()) setState,
            ) {
              Future<void> submit() async {
                if (!(formKey.currentState?.validate() ?? false)) return;
                setState(() => busy = true);
                final String? error = await provider.joinGroup(
                  controller.text.trim().toUpperCase(),
                );
                if (!dialogContext.mounted) return;
                setState(() => busy = false);
                if (error == null) {
                  Navigator.of(dialogContext).pop();
                  if (context.mounted) {
                    showAppSnackBar(context, 'You joined the group.');
                  }
                } else {
                  showAppSnackBar(dialogContext, error, isError: true);
                }
              }

              return AlertDialog(
                title: const Text('Join a group'),
                content: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Text(
                        'Ask a group admin for the 6-character invite code.',
                        style: TextStyle(fontSize: 13, height: 1.4),
                      ),
                      const SizedBox(height: 16),
                      AppTextField(
                        controller: controller,
                        label: 'Invite code',
                        hint: 'TEAM24',
                        prefixIcon: Icons.vpn_key_outlined,
                        textCapitalization: TextCapitalization.characters,
                        maxLength: 8,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(
                            RegExp('[A-Za-z0-9]'),
                          ),
                        ],
                        validator: Validators.inviteCode,
                        onSubmitted: (_) => submit(),
                      ),
                    ],
                  ),
                ),
                actions: <Widget>[
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => Navigator.of(dialogContext).pop(),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: busy ? null : submit,
                    child: busy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Join'),
                  ),
                ],
              );
            },
      ),
    );
    controller.dispose();
  }
}
