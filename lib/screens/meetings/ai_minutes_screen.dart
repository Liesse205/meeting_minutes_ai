import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../models/action_item.dart';
import '../../models/decision.dart';
import '../../models/meeting.dart';
import '../../models/meeting_analysis.dart';
import '../../models/minutes_draft.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/state_views.dart';

/// Read-only view of the AI's draft (or the confirmed minutes). Editing happens
/// on the review screen so that confirmation is always an explicit action.
class AiMinutesScreen extends StatelessWidget {
  const AiMinutesScreen({super.key, required this.args});

  final MeetingRouteArgs args;

  @override
  Widget build(BuildContext context) {
    final MeetingProvider meetings = context.watch<MeetingProvider>();
    final ActionItemProvider tasks = context.watch<ActionItemProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('AI minutes')),
      body: StreamBuilder<Meeting?>(
        stream: meetings.watchMeeting(args.meetingId),
        initialData: meetings.byId(args.meetingId),
        builder: (BuildContext context, AsyncSnapshot<Meeting?> snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const LoadingView(message: 'Loading minutes…');
          }
          final Meeting? meeting = snapshot.data;
          if (meeting == null) {
            return const EmptyStateView(
              icon: Icons.event_busy_outlined,
              title: 'Meeting not found',
              message: 'This meeting may have been deleted.',
            );
          }
          if (meeting.minutesConfirmed) {
            return _ConfirmedMinutes(meeting: meeting, tasks: tasks);
          }
          final Map<String, dynamic>? raw = meeting.analysisDraft;
          if (raw != null) {
            return _DraftMinutes(
              meeting: meeting,
              analysis: MeetingAnalysis.fromMap(raw),
            );
          }
          return _NoDraft(meeting: meeting);
        },
      ),
    );
  }
}

class _DraftMinutes extends StatelessWidget {
  const _DraftMinutes({required this.meeting, required this.analysis});

  final Meeting meeting;
  final MeetingAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final MinutesDraft draft = MinutesDraft.fromAnalysis(analysis);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: <Widget>[
        Text(
          meeting.title,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${meeting.groupName} · ${AppDate.dateTime(meeting.scheduledAt)}',
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        const NoticeBanner(
          title: 'AI draft — not confirmed',
          icon: Icons.auto_awesome_outlined,
          color: AppColors.warning,
          background: AppColors.warningLight,
          message:
              'This is what the AI extracted from the transcript. A participant must review '
              'and confirm it before it becomes the official minutes.',
        ),
        if (analysis.notice != null) ...<Widget>[
          const SizedBox(height: 10),
          NoticeBanner(
            icon: Icons.info_outline_rounded,
            message: analysis.notice!,
          ),
        ],
        const SizedBox(height: 18),
        _SectionCard(
          title: 'Summary',
          child: Text(
            draft.summary.trim().isEmpty
                ? 'No summary was produced.'
                : draft.summary,
            style: const TextStyle(fontSize: 13.5, height: 1.55),
          ),
        ),
        if (draft.keyPoints.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _BulletCard(title: 'Discussion points', items: draft.keyPoints),
        ],
        if (draft.decisions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _BulletCard(
            title: 'Decisions',
            items: draft.decisions,
            icon: Icons.gavel_rounded,
            color: AppColors.info,
          ),
        ],
        if (draft.actionItems.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _SectionCard(
            title: 'Proposed action items',
            child: Column(
              children: <Widget>[
                for (int i = 0; i < draft.actionItems.length; i++) ...<Widget>[
                  _ActionPreview(item: draft.actionItems[i]),
                  if (i != draft.actionItems.length - 1)
                    const Divider(height: 20),
                ],
              ],
            ),
          ),
        ],
        if (draft.openQuestions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          _BulletCard(
            title: 'Open questions',
            items: draft.openQuestions,
            icon: Icons.help_outline_rounded,
            color: AppColors.warning,
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'Drafted ${AppDate.relative(analysis.generatedAt)}'
          '${analysis.model == null ? '' : ' by ${analysis.model}'}',
          style: const TextStyle(fontSize: 11, color: AppColors.textTertiary),
        ),
        const SizedBox(height: 22),
        AppButton(
          label: 'Review and confirm minutes',
          icon: Icons.fact_check_outlined,
          onPressed: () => Navigator.of(context).pushNamed(
            AppRoutes.meetingReview,
            arguments: MeetingRouteArgs(
              meetingId: meeting.id,
              groupId: meeting.groupId,
            ),
          ),
        ),
      ],
    );
  }
}

class _ConfirmedMinutes extends StatelessWidget {
  const _ConfirmedMinutes({required this.meeting, required this.tasks});

  final Meeting meeting;
  final ActionItemProvider tasks;

  @override
  Widget build(BuildContext context) {
    final List<ActionItem> items = tasks.forMeeting(meeting.id);
    return StreamBuilder<List<Decision>>(
      stream: context.read<MeetingProvider>().watchDecisions(meeting.id),
      builder: (BuildContext context, AsyncSnapshot<List<Decision>> decisionSnapshot) {
        final List<Decision> decisions =
            decisionSnapshot.data ?? const <Decision>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: <Widget>[
            Text(
              meeting.title,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${meeting.groupName} · ${AppDate.dateTime(meeting.scheduledAt)}',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            NoticeBanner(
              title: 'Confirmed minutes',
              icon: Icons.verified_outlined,
              color: AppColors.success,
              background: AppColors.successLight,
              message: meeting.confirmedAt == null
                  ? 'These minutes have been reviewed and confirmed.'
                  : 'Confirmed ${AppDate.relative(meeting.confirmedAt)}. Decisions and action '
                        'items below are final and shared with the group.',
            ),
            const SizedBox(height: 18),
            _SectionCard(
              title: 'Summary',
              child: Text(
                meeting.summary.trim().isEmpty
                    ? 'No summary recorded.'
                    : meeting.summary,
                style: const TextStyle(fontSize: 13.5, height: 1.55),
              ),
            ),
            if (meeting.keyPoints.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              _BulletCard(title: 'Discussion points', items: meeting.keyPoints),
            ],
            if (decisions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              _BulletCard(
                title: 'Decisions',
                items: decisions.map((Decision d) => d.text).toList(),
                icon: Icons.gavel_rounded,
                color: AppColors.info,
              ),
            ],
            if (items.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              _SectionCard(
                title: 'Action items',
                child: Column(
                  children: <Widget>[
                    for (int i = 0; i < items.length; i++) ...<Widget>[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(
                            items[i].isDone
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked,
                            size: 18,
                            color: items[i].isDone
                                ? AppColors.success
                                : AppColors.textTertiary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  items[i].description,
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 1.4,
                                    decoration: items[i].isDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${items[i].ownerLabel} · ${AppDate.dueLabel(items[i].dueDate)}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (i != items.length - 1) const Divider(height: 20),
                    ],
                  ],
                ),
              ),
            ],
            if (meeting.openQuestions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              _BulletCard(
                title: 'Open questions',
                items: meeting.openQuestions,
                icon: Icons.help_outline_rounded,
                color: AppColors.warning,
              ),
            ],
            const SizedBox(height: 22),
            AppButton(
              label: 'Open meeting',
              variant: AppButtonVariant.outline,
              icon: Icons.event_note_outlined,
              onPressed: () => Navigator.of(context).pushNamed(
                AppRoutes.meetingDetails,
                arguments: MeetingRouteArgs(
                  meetingId: meeting.id,
                  groupId: meeting.groupId,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NoDraft extends StatelessWidget {
  const _NoDraft({required this.meeting});

  final Meeting meeting;

  @override
  Widget build(BuildContext context) {
    final bool failed = meeting.analysisStatus.isFailed;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: <Widget>[
        EmptyStateView(
          icon: failed
              ? Icons.error_outline_rounded
              : Icons.auto_awesome_outlined,
          title: failed ? 'AI analysis failed' : 'No AI minutes yet',
          message:
              meeting.processingError ??
              (meeting.transcriptStatus.isReady
                  ? 'A transcript is ready. Run the AI analysis to draft the summary, decisions '
                        'and action items.'
                  : 'Record the meeting or add a transcript first, then the AI can draft the '
                        'minutes.'),
        ),
        const SizedBox(height: 14),
        if (meeting.transcriptStatus.isReady)
          AppButton(
            label: 'Generate AI minutes',
            icon: Icons.auto_awesome_outlined,
            onPressed: () => Navigator.of(context).pushNamed(
              AppRoutes.meetingProcessing,
              arguments: ProcessingRouteArgs(
                meetingId: meeting.id,
                groupId: meeting.groupId,
                retryAnalysisOnly: true,
              ),
            ),
          )
        else
          AppButton(
            label: 'Open transcript',
            icon: Icons.article_outlined,
            onPressed: () => Navigator.of(context).pushNamed(
              AppRoutes.meetingTranscript,
              arguments: MeetingRouteArgs(
                meetingId: meeting.id,
                groupId: meeting.groupId,
              ),
            ),
          ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _BulletCard extends StatelessWidget {
  const _BulletCard({
    required this.title,
    required this.items,
    this.icon = Icons.circle,
    this.color = AppColors.textTertiary,
  });

  final String title;
  final List<String> items;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return _SectionCard(
      title: title,
      child: Column(
        children: <Widget>[
          for (final String item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Icon(icon, size: 12, color: color),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(fontSize: 13, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionPreview extends StatelessWidget {
  const _ActionPreview({required this.item});

  final ActionItemDraft item;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.task_alt_rounded,
            size: 15,
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                item.description,
                style: const TextStyle(fontSize: 13.5, height: 1.4),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.ownerLabel} · ${item.dueDate == null ? 'No deadline' : AppDate.dueLabel(item.dueDate)}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: item.isUnassigned || item.dueDate == null
                      ? AppColors.warning
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
