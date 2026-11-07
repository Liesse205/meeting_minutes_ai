import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/validators.dart';
import '../../models/app_user.dart';
import '../../models/group.dart';
import '../../providers/auth_provider.dart';
import '../../providers/group_provider.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_text_field.dart';

class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _description = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final GroupProvider provider = context.read<GroupProvider>();
    final AppUser? user = context.read<AuthProvider>().user;
    if (user == null) {
      showAppSnackBar(context, 'You are not signed in.', isError: true);
      return;
    }

    setState(() => _busy = true);
    final Group? group = await provider.createGroup(
      name: _name.text.trim(),
      description: _description.text.trim(),
      owner: user,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (group == null) {
      showAppSnackBar(
        context,
        provider.error ?? 'The group could not be created.',
        isError: true,
      );
      return;
    }

    await _showInviteCode(group);
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.groupDetails,
      arguments: GroupRouteArgs(group.id),
    );
  }

  Future<void> _showInviteCode(Group group) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        icon: const Icon(
          Icons.celebration_outlined,
          color: AppColors.success,
          size: 28,
        ),
        title: const Text('Group created'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Invite teammates to “${group.name}” with this code.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                group.inviteCode,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  letterSpacing: 5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: group.inviteCode));
              showAppSnackBar(context, 'Invite code copied.');
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create a group')),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: <Widget>[
              const NoticeBanner(
                title: 'What is a group?',
                message:
                    'A group is a private workspace for a team. Only its members can see its '
                    'meetings, transcripts, decisions and action items.',
              ),
              const SizedBox(height: 20),
              AppTextField(
                controller: _name,
                label: 'Group name',
                hint: 'Product Team',
                prefixIcon: Icons.groups_2_outlined,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: 60,
                validator: Validators.groupName,
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _description,
                label: 'Description (optional)',
                hint: 'What does this team work on?',
                maxLines: 3,
                maxLength: 240,
                textCapitalization: TextCapitalization.sentences,
                helperText: 'Shown to members on the group page.',
              ),
              const SizedBox(height: 20),
              AppCard(
                color: AppColors.surfaceMuted,
                borderColor: AppColors.surfaceMuted,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Icon(
                      Icons.admin_panel_settings_outlined,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'You will be the owner of this group. You can invite members with an '
                        'invite code, promote them to admin, or remove them later.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.45,
                          color: AppColors.textSecondary.withValues(
                            alpha: 0.95,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              AppButton(
                label: 'Create group',
                icon: Icons.add_rounded,
                loading: _busy,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
