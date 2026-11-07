import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../models/action_item.dart';
import '../../models/app_user.dart';
import '../../models/decision.dart';
import '../../models/group.dart';
import '../../models/group_member.dart';
import '../../models/meeting.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/profile_provider.dart';
import '../../services/app_services.dart';
import '../../widgets/action_item_tile.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/audio_player_card.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/state_views.dart';

/// Everything about one meeting: recording, transcript, AI draft, confirmed
/// minutes, decisions, action items, carryover and PDF export.
class MeetingDetailsScreen extends StatefulWidget {
  const MeetingDetailsScreen({
    super.key,
    required this.meetingId,
    this.groupId,
  });

  final String meetingId;
  final String? groupId;

  @override
  State<MeetingDetailsScreen> createState() => _MeetingDetailsScreenState();
}

class _MeetingDetailsScreenState extends State<MeetingDetailsScreen> {
  Group? _group;
  List<ActionItem> _carryover = const <ActionItem>[];
  bool _exporting = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final AppServices services = context.read<AppServices>();
    final GroupProvider groups = context.read<GroupProvider>();
    try {
      final Meeting? meeting = await services.meetings.getMeeting(
        widget.meetingId,
      );
      final String groupId = meeting?.groupId ?? widget.groupId ?? '';
      if (groupId.isEmpty) return;
      final Group? group =
          groups.byId(groupId) ?? await services.groups.getGroup(groupId);
      final List<ActionItem> carryover = await services.actionItems
          .getCarriedOverItems(groupId, forMeetingId: widget.meetingId);
      if (!mounted) return;
      setState(() {
        _group = group;
        _carryover = carryover;
      });
    } catch (_) {
      // The main meeting stream shows the user-facing error.
    }
  }

  Future<void> _startFlow(Meeting meeting) async {
    final Group? group =
        _group ?? context.read<GroupProvider>().byId(meeting.groupId);
    if (group == null) {
      showAppSnackBar(
        context,
        'The group for this meeting is unavailable.',
        isError: true,
      );
      return;
    }
    Navigator.of(context).pushNamed(
      AppRoutes.meetingConsent,
      arguments: MeetingFlowArgs(meeting: meeting, group: group),
    );
  }

  Future<void> _resetRecording(Meeting meeting) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Reset the recording state?',
      message:
          'The meeting will be marked as scheduled again. Any audio that was captured but '
          'not processed is no longer available.',
      confirmLabel: 'Reset meeting',
      icon: Icons.restart_alt_rounded,
    );
    if (!confirmed || !mounted) return;
    final String? error = await context.read<MeetingProvider>().cancelRecording(
      meeting,
    );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error ?? 'Meeting reset to scheduled.',
      isError: error != null,
    );
  }

  Future<void> _retryProcessing(Meeting meeting) async {
    Navigator.of(context).pushNamed(
      AppRoutes.meetingProcessing,
      arguments: ProcessingRouteArgs(
        meetingId: meeting.id,
        groupId: meeting.groupId,
        retryAnalysisOnly: meeting.transcriptStatus.isReady,
        localFilePath: meeting.audioStoragePath,
        durationSeconds: meeting.durationSeconds,
      ),
    );
  }

  Future<void> _exportPdf(Meeting meeting, {required bool share}) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final AppServices services = context.read<AppServices>();
    final ActionItemProvider actionItems = context.read<ActionItemProvider>();
    final ProfileProvider profileProvider = context.read<ProfileProvider>();
    final AuthProvider auth = context.read<AuthProvider>();
    try {
      final List<Decision> decisions = await services.meetings.getDecisions(
        meeting.id,
      );
      final List<ActionItem> items = actionItems.forMeeting(meeting.id);
      final AppUser? user = profileProvider.profile ?? auth.user;
      final File file = await services.pdf.build(
        meeting: meeting,
        group: _group,
        decisions: decisions,
        actionItems: items,
        preparedBy: user?.displayName ?? 'Attendee',
      );
      if (!mounted) return;
      if (share) {
        await services.pdf.share(file);
      } else {
        await services.pdf.print(file);
      }
    } catch (error) {
      if (mounted) {
        showAppSnackBar(
          context,
          'The PDF could not be created: $error',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _deleteRecording(Meeting meeting) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Delete the recording?',
      message:
          'The audio file reference is removed. The transcript, decisions and action items '
          'are kept.',
      confirmLabel: 'Delete audio',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    final String? error = await context.read<MeetingProvider>().deleteRecording(
      meeting,
    );
    if (!mounted) return;
    showAppSnackBar(
      context,
      error ?? 'Recording deleted.',
      isError: error != null,
    );
  }

  Future<void> _deleteMeeting(Meeting meeting, GroupRole? role) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Delete this meeting?',
      message:
          'The meeting, transcript and decisions will be removed. Action items already '
          'created from it stay in your team\'s task list.',
      confirmLabel: 'Delete meeting',
      destructive: true,
      icon: Icons.event_busy_outlined,
    );
    if (!confirmed || !mounted) return;
    setState(() => _deleting = true);
    final String? error = await context.read<MeetingProvider>().deleteMeeting(
      meeting,
      role: role,
    );
    if (!mounted) return;
    setState(() => _deleting = false);
    if (error != null) {
      showAppSnackBar(context, error, isError: true);
      return;
    }
    showAppSnackBar(context, 'Meeting deleted.');
    Navigator.of(context).pop();
  }

  Future<void> _toggleAction(ActionItem item) async {
    final GroupProvider groups = context.read<GroupProvider>();
    final String? error = await context.read<ActionItemProvider>().updateStatus(
      item: item,
      status: item.isDone ? ActionStatus.open : ActionStatus.done,
      role: groups.roleIn(item.groupId),
    );
    if (!mounted) return;
    if (error != null) showAppSnackBar(context, error, isError: true);
  }

  @override
  Widget build(BuildContext context) {
    final MeetingProvider meetingProvider = context.watch<MeetingProvider>();
    final GroupProvider groupProvider = context.watch<GroupProvider>();
    final ActionItemProvider taskProvider = context.watch<ActionItemProvider>();
    final String uid = context.watch<AuthProvider>().user?.uid ?? '';

    return StreamBuilder<Meeting?>(
      stream: meetingProvider.watchMeeting(widget.meetingId),
      initialData: meetingProvider.byId(widget.meetingId),
      builder: (BuildContext context, AsyncSnapshot<Meeting?> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Scaffold(body: LoadingView(message: 'Loading meeting…'));
        }
        final Meeting? meeting = snapshot.data;
        if (meeting == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Meeting')),
            body: const EmptyStateView(
              icon: Icons.event_busy_outlined,
              title: 'Meeting not found',
              message: 'It may have been deleted, or you no longer have access to its group.',
            ),
          );
        }

        final Group? group = _group ?? groupProvider.byId(meeting.groupId);
        final GroupRole? role =
            groupProvider.roleIn(meeting.groupId) ??
            (group != null && group.contains(uid) ? group.roleOf(uid) : null);
        final bool canManage =
            meeting.createdBy == uid || (role?.canManageGroup ?? false);
        final List<ActionItem> items = taskProvider.forMeeting(meeting.id);

        return Scaffold(
          appBar: AppBar(
            title: const Text('Meeting'),
            actions: <Widget>[
              if (canManage)
                PopupMenuButton<String>(
                  tooltip: 'Meeting options',
                  enabled: !_deleting,
                  onSelected: (String value) {
                    switch (value) {
                      case 'delete_audio':
                        _deleteRecording(meeting);
                      case 'delete':
                        _deleteMeeting(meeting, role);
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: 'delete_audio',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.audio_file_outlined),
                            title: Text('Delete recording'),
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'delete',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.delete_outline,
                              color: AppColors.error,
                            ),
                            title: Text(
                              'Delete meeting',
                              style: TextStyle(color: AppColors.error),
                            ),
                          ),
                        ),
                      ],
                ),
              const SizedBox(width: 4),
            ],
          ),
          body: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () async {
              meetingProvider.reload();
              taskProvider.reload();
              await Future<void>.delayed(const Duration(milliseconds: 500));
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
              children: <Widget>[
                _header(context, meeting, role),
                const SizedBox(height: 14),
                _statusPanel(context, meeting, group, canManage),
                if (meeting.description.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 18),
                  const SectionHeader(title: 'Agenda'),
                  AppCard(
                    child: Text(
                      meeting.description,
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                _overview(meeting),
                if (meeting.summary.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 18),
                  SectionHeader(
                    title: 'Summary',
                    actionLabel: 'AI minutes',
                    onAction: () => _openMinutes(context, meeting),
                  ),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          meeting.summary,
                          style: const TextStyle(fontSize: 13.5, height: 1.55),
                        ),
                        if (meeting.keyPoints.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          const SizedBox(height: 10),
                          for (final String point in meeting.keyPoints.take(4))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  const Padding(
                                    padding: EdgeInsets.only(top: 6),
                                    child: Icon(
                                      Icons.circle,
                                      size: 5,
                                      color: AppColors.textTertiary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      point,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        if (meeting.openQuestions.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 6),
                          Text(
                            '${meeting.openQuestions.length} open '
                            '${meeting.openQuestions.length == 1 ? 'question' : 'questions'}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (meeting.minutesConfirmed ||
                    meeting.analysisStatus.isReady) ...<Widget>[
                  const SizedBox(height: 18),
                  const SectionHeader(
                    title: 'Decisions',
                    subtitle: 'Confirmed by the attendees',
                  ),
                  StreamBuilder<List<Decision>>(
                    stream: meetingProvider.watchDecisions(meeting.id),
                    builder:
                        (
                          BuildContext context,
                          AsyncSnapshot<List<Decision>> decisionSnapshot,
                        ) {
                          final List<Decision> decisions =
                              decisionSnapshot.data ?? const <Decision>[];
                          if (decisions.isEmpty) {
                            return const AppCard(
                              child: Text(
                                'No decisions are confirmed yet.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            );
                          }
                          return AppCard(
                            child: Column(
                              children: <Widget>[
                                for (
                                  int i = 0;
                                  i < decisions.length;
                                  i++
                                ) ...<Widget>[
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      const Padding(
                                        padding: EdgeInsets.only(top: 2),
                                        child: Icon(
                                          Icons.gavel_rounded,
                                          size: 15,
                                          color: AppColors.info,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          decisions[i].text,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            height: 1.45,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (i != decisions.length - 1)
                                    const Divider(height: 18),
                                ],
                              ],
                            ),
                          );
                        },
                  ),
                ],
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'Action items',
                  subtitle: items.isEmpty
                      ? null
                      : '${items.where((ActionItem i) => !i.isDone).length} outstanding of ${items.length}',
                  actionLabel: 'All my tasks',
                  onAction: () =>
                      Navigator.of(context).pushNamed(AppRoutes.myTasks),
                ),
                if (items.isEmpty)
                  const AppCard(
                    child: Text(
                      'No action items yet. They are created when the minutes are confirmed, or '
                      'you can add them while reviewing the AI draft.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  for (final ActionItem item in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ActionItemTile(
                        item: item,
                        showMeeting: false,
                        onTap: () => Navigator.of(context).pushNamed(
                          AppRoutes.actionItemDetails,
                          arguments: item.id,
                        ),
                        onToggleDone: () => _toggleAction(item),
                      ),
                    ),
                if (!meeting.isCompleted && _carryover.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 18),
                  const SectionHeader(
                    title: 'Carried over',
                    subtitle: 'Unfinished work from earlier meetings stays visible here',
                  ),
                  for (final ActionItem item in _carryover.take(6))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ActionItemTile(
                        item: item,
                        onTap: () => Navigator.of(context).pushNamed(
                          AppRoutes.actionItemDetails,
                          arguments: item.id,
                        ),
                        onToggleDone: () => _toggleAction(item),
                      ),
                    ),
                ],
                if (meeting.hasRecording) ...<Widget>[
                  const SizedBox(height: 18),
                  const SectionHeader(title: 'Recording'),
                  AudioPlayerCard(
                    source: meeting.audioUrl ?? meeting.audioStoragePath ?? '',
                  ),
                  if (canManage)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton.icon(
                        onPressed: () => _deleteRecording(meeting),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 17,
                        ),
                        label: const Text('Delete recording'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 22),
                AppButton(
                  label: 'View transcript',
                  icon: Icons.article_outlined,
                  variant: AppButtonVariant.outline,
                  onPressed: () => Navigator.of(context).pushNamed(
                    AppRoutes.meetingTranscript,
                    arguments: MeetingRouteArgs(
                      meetingId: meeting.id,
                      groupId: meeting.groupId,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                AppButton(
                  label: meeting.minutesConfirmed
                      ? 'View confirmed minutes'
                      : 'View AI minutes',
                  icon: Icons.auto_awesome_outlined,
                  variant: AppButtonVariant.text,
                  onPressed: () => _openMinutes(context, meeting),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, Meeting meeting, GroupRole? role) {
    return Container(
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  meeting.status.label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const Spacer(),
              if (role != null)
                Text(
                  role.label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            meeting.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${meeting.groupName.isEmpty ? (_group?.name ?? '') : meeting.groupName} · '
            '${AppDate.fullDate(meeting.scheduledAt)} · ${AppDate.time(meeting.scheduledAt)}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              AvatarStack(
                names: meeting.participants
                    .map((MeetingParticipant p) => p.name)
                    .toList(),
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${meeting.participantCount} participant${meeting.participantCount == 1 ? '' : 's'}'
                  '${meeting.durationSeconds > 0 ? ' · ${meeting.durationLabel}' : ''}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusPanel(
    BuildContext context,
    Meeting meeting,
    Group? group,
    bool canManage,
  ) {
    if (meeting.minutesConfirmed) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(
                  Icons.verified_rounded,
                  color: AppColors.success,
                  size: 19,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Minutes confirmed',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  meeting.confirmedAt == null
                      ? ''
                      : AppDate.relative(meeting.confirmedAt),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: AppButton(
                    label: 'Share PDF',
                    icon: Icons.ios_share_rounded,
                    compact: true,
                    loading: _exporting,
                    onPressed: () => _exportPdf(meeting, share: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Print',
                    icon: Icons.print_outlined,
                    variant: AppButtonVariant.outline,
                    compact: true,
                    onPressed: _exporting
                        ? null
                        : () => _exportPdf(meeting, share: false),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (meeting.needsReview) {
      return AppCard(
        color: AppColors.warningLight,
        borderColor: AppColors.warning.withValues(alpha: 0.3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(
                  Icons.rate_review_outlined,
                  size: 18,
                  color: Color(0xFF92400E),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI minutes are ready for review',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Check the summary, decisions, owners and deadlines before confirming.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: Color(0xFF92400E),
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Review AI minutes',
              icon: Icons.fact_check_outlined,
              compact: true,
              onPressed: () => Navigator.of(context).pushNamed(
                AppRoutes.meetingReview,
                arguments: MeetingRouteArgs(
                  meetingId: meeting.id,
                  groupId: meeting.groupId,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (meeting.status == MeetingStatus.recording) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const NoticeBanner(
              title: 'Recording state active',
              icon: Icons.fiber_manual_record,
              color: AppColors.error,
              background: AppColors.errorLight,
              message:
                  'This meeting is marked as recording. If the app was closed, the audio was '
                  'not saved — reset the meeting to schedule it again.',
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: AppButton(
                    label: 'Start recording',
                    icon: Icons.mic_none_rounded,
                    compact: true,
                    onPressed: group == null ? null : () => _startFlow(meeting),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton(
                    label: 'Reset',
                    icon: Icons.restart_alt_rounded,
                    variant: AppButtonVariant.outline,
                    compact: true,
                    onPressed: canManage
                        ? () => _resetRecording(meeting)
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (meeting.isProcessing) {
      final bool failed =
          meeting.analysisStatus.isFailed || meeting.transcriptStatus.isFailed;
      final bool needsTranscript =
          meeting.transcriptStatus.isFailed &&
          !meeting.transcriptStatus.isReady;
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  failed
                      ? Icons.error_outline_rounded
                      : Icons.auto_awesome_outlined,
                  size: 18,
                  color: failed ? AppColors.error : AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    failed
                        ? 'Processing needs attention'
                        : 'Minutes are being prepared',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              meeting.processingError ??
                  (meeting.analysisStatus.isReady
                      ? 'The AI draft is ready for a participant to review.'
                      : 'Transcription and AI analysis are in progress.'),
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: needsTranscript ? 'Open transcript' : 'Retry processing',
              icon: needsTranscript
                  ? Icons.article_outlined
                  : Icons.refresh_rounded,
              variant: AppButtonVariant.outline,
              compact: true,
              onPressed: needsTranscript
                  ? () => Navigator.of(context).pushNamed(
                      AppRoutes.meetingTranscript,
                      arguments: MeetingRouteArgs(
                        meetingId: meeting.id,
                        groupId: meeting.groupId,
                      ),
                    )
                  : () => _retryProcessing(meeting),
            ),
          ],
        ),
      );
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Ready when you are',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Everyone listed above will be recorded. Confirm the consent notice, then record '
            'the meeting on this device.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Start recording',
            icon: Icons.mic_none_rounded,
            compact: true,
            onPressed: group == null ? null : () => _startFlow(meeting),
          ),
        ],
      ),
    );
  }

  Widget _overview(Meeting meeting) {
    return AppCard(
      child: Column(
        children: <Widget>[
          _metaRow(
            Icons.event_outlined,
            'Scheduled',
            AppDate.dateTime(meeting.scheduledAt),
          ),
          const Divider(height: 18),
          _metaRow(
            Icons.timer_outlined,
            'Duration',
            meeting.durationSeconds <= 0
                ? 'Not recorded'
                : meeting.durationLabel,
          ),
          const Divider(height: 18),
          _metaRow(
            Icons.person_outline_rounded,
            'Organiser',
            meeting.createdByName.isEmpty ? 'Unknown' : meeting.createdByName,
          ),
          const Divider(height: 18),
          _metaRow(
            Icons.people_alt_outlined,
            'Participants',
            meeting.participants.isEmpty
                ? 'None recorded'
                : meeting.participants
                      .map((MeetingParticipant p) => p.name)
                      .join(', '),
          ),
          if (meeting.aiModel != null &&
              meeting.aiModel!.isNotEmpty) ...<Widget>[
            const Divider(height: 18),
            _metaRow(Icons.auto_awesome_outlined, 'AI model', meeting.aiModel!),
          ],
        ],
      ),
    );
  }

  Widget _metaRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 16, color: AppColors.textTertiary),
        const SizedBox(width: 10),
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  void _openMinutes(BuildContext context, Meeting meeting) {
    Navigator.of(context).pushNamed(
      AppRoutes.meetingMinutes,
      arguments: MeetingRouteArgs(
        meetingId: meeting.id,
        groupId: meeting.groupId,
      ),
    );
  }
}
