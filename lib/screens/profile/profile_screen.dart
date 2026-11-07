import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../models/action_item.dart';
import '../../models/app_user.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/app_services.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/avatars_and_chips.dart';

/// Account, preferences, backend information and session management.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AuthProvider auth = context.watch<AuthProvider>();
    final ProfileProvider profileProvider = context.watch<ProfileProvider>();
    final GroupProvider groups = context.watch<GroupProvider>();
    final MeetingProvider meetings = context.watch<MeetingProvider>();
    final ActionItemProvider tasks = context.watch<ActionItemProvider>();
    final AppServices services = context.read<AppServices>();

    final AppUser? user = profileProvider.profile ?? auth.user;
    if (user == null) {
      return const Scaffold(body: Center(child: Text('Not signed in')));
    }
    final int openTasks = tasks.myItems
        .where((ActionItem i) => !i.isDone)
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: <Widget>[
          if (services.isSandbox)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: NoticeBanner(
                title: 'Offline sandbox',
                icon: Icons.science_outlined,
                color: AppColors.warning,
                background: AppColors.warningLight,
                message:
                    services.bootMessage ??
                    'This build stores its data on the device. AI transcription and Gemini '
                        'analysis require the Firebase backend.',
              ),
            ),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                  child: MemberAvatar(name: user.displayName, size: 58),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        user.displayName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 12.5,
                        ),
                      ),
                      if (user.jobTitle != null &&
                          user.jobTitle!.trim().isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          user.jobTitle!,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit profile',
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.editProfile),
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: _Stat(
                  label: 'Groups',
                  value: '${groups.groups.length}',
                  icon: Icons.groups_2_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                  label: 'Meetings',
                  value: '${meetings.meetings.length}',
                  icon: Icons.event_note_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Stat(
                  label: 'Open tasks',
                  value: '$openTasks',
                  icon: Icons.pending_actions_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Account'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                _tile(
                  context,
                  icon: Icons.person_outline_rounded,
                  title: 'Edit profile',
                  subtitle: 'Name and job title',
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.editProfile),
                ),
                const Divider(height: 1),
                _tile(
                  context,
                  icon: Icons.lock_reset_rounded,
                  title: 'Send password reset email',
                  subtitle: user.email,
                  onTap: () => _sendPasswordReset(context, user.email),
                ),
                const Divider(height: 1),
                StreamBuilder<AppUser?>(
                  stream: services.users.watchProfile(user.uid),
                  initialData: user,
                  builder:
                      (BuildContext context, AsyncSnapshot<AppUser?> snapshot) {
                        final bool enabled =
                            snapshot.data?.notificationsEnabled ??
                            user.notificationsEnabled;
                        return SwitchListTile(
                          secondary: const Icon(
                            Icons.notifications_none_rounded,
                            size: 21,
                          ),
                          title: const Text(
                            'Deadline reminders',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: const Text(
                            'Notify me at 09:00 on the day a task is due',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          value: enabled,
                          onChanged: profileProvider.saving
                              ? null
                              : (bool value) =>
                                    _setNotifications(context, value),
                        );
                      },
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SectionHeader(title: 'Workspace'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: <Widget>[
                _tile(
                  context,
                  icon: services.backendIcon,
                  title: 'Backend',
                  subtitle: services.backendLabel,
                  trailing: const SizedBox.shrink(),
                ),
                const Divider(height: 1),
                _tile(
                  context,
                  icon: Icons.science_outlined,
                  title: 'AI provider',
                  subtitle: services.isSandbox
                      ? 'On-device rule-based analysis (no transcription)'
                      : 'Gemini via Cloud Functions',
                  trailing: const SizedBox.shrink(),
                ),
                const Divider(height: 1),
                _tile(
                  context,
                  icon: Icons.privacy_tip_outlined,
                  title: 'Privacy and recording',
                  subtitle: 'How meetings are recorded and processed',
                  onTap: () => _showPrivacy(context),
                ),
                const Divider(height: 1),
                _tile(
                  context,
                  icon: Icons.info_outline_rounded,
                  title: 'About',
                  subtitle: 'Version ${AppConfig.appVersion}',
                  onTap: () => _showAbout(context),
                ),
                if (services.isSandbox) ...<Widget>[
                  const Divider(height: 1),
                  _tile(
                    context,
                    icon: Icons.restart_alt_rounded,
                    title: 'Reset sample workspace',
                    subtitle: 'Delete local data and restore the demo account',
                    destructive: true,
                    onTap: () => _resetSandbox(context),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          AppButton(
            label: 'Sign out',
            icon: Icons.logout_rounded,
            variant: AppButtonVariant.outline,
            onPressed: auth.busy ? null : () => _signOut(context),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              'Member since ${AppDate.dayMonthYear(user.createdAt)}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textTertiary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    VoidCallback? onTap,
    Widget? trailing,
    bool destructive = false,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Icon(
        icon,
        size: 21,
        color: destructive ? AppColors.error : AppColors.textSecondary,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: destructive ? AppColors.error : AppColors.textPrimary,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, height: 1.4),
            ),
      trailing:
          trailing ??
          (onTap == null
              ? null
              : const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AppColors.textTertiary,
                )),
    );
  }

  Future<void> _setNotifications(BuildContext context, bool value) async {
    final ProfileProvider profileProvider = context.read<ProfileProvider>();
    final ActionItemProvider tasks = context.read<ActionItemProvider>();
    final AppServices services = context.read<AppServices>();
    final bool ok = await profileProvider.setNotificationsEnabled(value);
    if (!context.mounted) return;
    if (!ok) {
      showAppSnackBar(
        context,
        profileProvider.error ?? 'The preference could not be saved.',
        isError: true,
      );
      return;
    }
    await services.notifications.syncTaskReminders(
      tasks.myItems,
      enabled: value,
    );
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      value ? 'Deadline reminders are on.' : 'Deadline reminders are off.',
    );
  }

  Future<void> _sendPasswordReset(BuildContext context, String email) async {
    final AuthProvider auth = context.read<AuthProvider>();
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Send a reset email?',
      message: 'We will send a password reset link to $email.',
      confirmLabel: 'Send',
      icon: Icons.mail_outline_rounded,
    );
    if (!confirmed || !context.mounted) return;
    final String? error = await auth.sendPasswordReset(email);
    if (!context.mounted) return;
    showAppSnackBar(
      context,
      error ?? 'Password reset email sent to $email.',
      isError: error != null,
    );
  }

  Future<void> _resetSandbox(BuildContext context) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Reset the sample workspace?',
      message:
          'All meetings, groups and tasks in the offline sandbox are deleted, and the '
          'demo data is restored. You will be signed out.',
      confirmLabel: 'Reset',
      destructive: true,
      icon: Icons.restart_alt_rounded,
    );
    if (!confirmed || !context.mounted) return;
    final AppServices services = context.read<AppServices>();
    await services.resetSandbox();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
  }

  Future<void> _signOut(BuildContext context) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You can sign back in with your email and password at any time.',
      confirmLabel: 'Sign out',
      icon: Icons.logout_rounded,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<AuthProvider>().signOut();
    if (!context.mounted) return;
    Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
  }

  void _showPrivacy(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Recording and privacy'),
        content: const SingleChildScrollView(
          child: Text(
            'Meeting Minutes AI records audio only after the organiser confirms the consent '
            'notice. Participants are shown in the meeting and can decline to take part.\n\n'
            'Recordings, transcripts, minutes and action items are readable only by members of '
            'the meeting\'s group. AI processing happens through a secure Cloud Function; the '
            'Gemini API key never reaches the device.\n\n'
            'The organiser or a group admin can delete a recording at any time from the meeting '
            'screen. Deleting the recording keeps the transcript and minutes.\n\n'
            'AI output is a draft. A person must review and confirm it before decisions and '
            'action items become final.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showAbout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(AppConfig.appName),
        content: Text(
          'Version ${AppConfig.appVersion}\n\n'
          'Turn meeting recordings into reviewed minutes, decisions and trackable action items '
          'with your team.\n\n'
          'Questions? ${AppConfig.privacyContact}',
          style: const TextStyle(fontSize: 13.5, height: 1.5),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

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
        children: <Widget>[
          Icon(icon, size: 17, color: AppColors.primary),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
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
