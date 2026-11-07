import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/validators.dart';
import '../../models/group.dart';
import '../../models/meeting.dart';
import '../../models/transcript.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/processing_provider.dart';
import '../../services/app_services.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/audio_player_card.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/state_views.dart';

/// Shows the stored transcript, lets a participant correct it and re-run the AI
/// analysis, and links to the drafted minutes.
class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({super.key, required this.args});

  final MeetingRouteArgs args;

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  bool _busy = false;
  String _busyLabel = '';

  Future<void> _copy(Transcript transcript) async {
    await Clipboard.setData(ClipboardData(text: transcript.text));
    if (mounted) {
      showAppSnackBar(context, 'Transcript copied to the clipboard.');
    }
  }

  Future<void> _edit(Meeting meeting, Transcript transcript) async {
    final TextEditingController controller = TextEditingController(
      text: transcript.text,
    );
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Edit transcript'),
        content: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              maxLines: 12,
              minLines: 6,
              textCapitalization: TextCapitalization.sentences,
              validator: Validators.transcript,
              decoration: const InputDecoration(
                hintText:
                    'Correct names, numbers and decisions before re-analysing.',
              ),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: const Text('Re-analyse'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null || !mounted) return;
    await _analyse(
      meeting,
      text,
      source: TranscriptSource.recorded,
      label: 'Updating transcript…',
    );
  }

  Future<void> _paste(Meeting meeting) async {
    final TextEditingController controller = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Add a transcript'),
        content: SizedBox(
          width: double.maxFinite,
          child: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              maxLines: 12,
              minLines: 6,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              validator: Validators.transcript,
              decoration: const InputDecoration(
                hintText:
                    'Maria: We agreed to move the launch.\n'
                    'Alex: I will update the brief by Friday.',
              ),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialogContext).pop(controller.text.trim());
              }
            },
            child: const Text('Analyse'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (text == null || !mounted) return;
    await _analyse(
      meeting,
      text,
      source: TranscriptSource.imported,
      label: 'Analysing transcript…',
    );
  }

  Future<void> _analyse(
    Meeting meeting,
    String text, {
    required TranscriptSource source,
    required String label,
  }) async {
    setState(() {
      _busy = true;
      _busyLabel = label;
    });
    final AppServices services = context.read<AppServices>();
    final ProcessingProvider processing = context.read<ProcessingProvider>();
    try {
      final Group? group = await services.groups.getGroup(meeting.groupId);
      if (group == null) {
        if (mounted) {
          showAppSnackBar(
            context,
            'The group for this meeting is unavailable.',
            isError: true,
          );
        }
        return;
      }
      final bool ok = await processing.analyseTranscriptText(
        meeting: meeting,
        group: group,
        text: text,
        source: source,
      );
      if (!mounted) return;
      if (ok) {
        showAppSnackBar(
          context,
          'Transcript saved. AI minutes are ready for review.',
        );
      } else {
        showAppSnackBar(
          context,
          context.read<ProcessingProvider>().error ?? 'Analysis failed.',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = '';
        });
      }
    }
  }

  Future<void> _retryTranscription(Meeting meeting) async {
    Navigator.of(context).pushNamed(
      AppRoutes.meetingProcessing,
      arguments: ProcessingRouteArgs(
        meetingId: meeting.id,
        groupId: meeting.groupId,
        localFilePath: meeting.audioStoragePath,
        durationSeconds: meeting.durationSeconds,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final MeetingProvider provider = context.watch<MeetingProvider>();
    final AppServices services = context.read<AppServices>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Transcript'),
        actions: <Widget>[
          if (provider.byId(widget.args.meetingId)?.needsReview ?? false)
            IconButton(
              tooltip: 'Review AI minutes',
              onPressed: _busy ? null : () => _openMinutes(context),
              icon: const Icon(Icons.rate_review_outlined),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: StreamBuilder<Meeting?>(
        stream: provider.watchMeeting(widget.args.meetingId),
        builder:
            (BuildContext context, AsyncSnapshot<Meeting?> meetingSnapshot) {
              final Meeting? meeting =
                  meetingSnapshot.data ?? provider.byId(widget.args.meetingId);
              return StreamBuilder<Transcript?>(
                stream: services.transcripts.watch(widget.args.meetingId),
                builder:
                    (
                      BuildContext context,
                      AsyncSnapshot<Transcript?> snapshot,
                    ) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const LoadingView(
                          message: 'Loading transcript…',
                        );
                      }
                      if (snapshot.hasError) {
                        return ErrorStateView(
                          title: 'Transcript unavailable',
                          message: snapshot.error.toString(),
                          onRetry: () => setState(() {}),
                        );
                      }
                      final Transcript? transcript = snapshot.data;
                      if (meeting == null) {
                        return const LoadingView(message: 'Loading meeting…');
                      }
                      if (transcript == null || transcript.isEmpty) {
                        return _empty(context, meeting, transcript);
                      }
                      return _content(context, meeting, transcript);
                    },
              );
            },
      ),
    );
  }

  Widget _empty(BuildContext context, Meeting meeting, Transcript? transcript) {
    if (meeting.transcriptStatus.isProcessing ||
        transcript?.status.isProcessing == true) {
      return const LoadingView(message: 'The recording is being transcribed…');
    }
    final bool failed =
        transcript?.status.isFailed == true ||
        meeting.transcriptStatus.isFailed;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: <Widget>[
        EmptyStateView(
          icon: failed ? Icons.mic_off_outlined : Icons.article_outlined,
          title: failed ? 'Transcription did not finish' : 'No transcript yet',
          message:
              transcript?.error ??
              (meeting.hasRecording
                  ? 'The recording is saved but no transcript has been produced. Try the '
                        'transcription again, or add the text manually.'
                  : 'This meeting has no recording. You can still add a transcript and let AI '
                        'draft the minutes from it.'),
        ),
        const SizedBox(height: 14),
        if (meeting.hasRecording && failed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppButton(
              label: 'Try transcription again',
              icon: Icons.refresh_rounded,
              onPressed: _busy ? null : () => _retryTranscription(meeting),
            ),
          ),
        AppButton(
          label: 'Add transcript manually',
          icon: Icons.edit_note_rounded,
          variant: AppButtonVariant.outline,
          onPressed: _busy ? null : () => _paste(meeting),
        ),
        if (_busy) ...<Widget>[
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Text(
                _busyLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _content(
    BuildContext context,
    Meeting meeting,
    Transcript transcript,
  ) {
    final String? audio = (transcript.audioUrl ?? '').isNotEmpty
        ? transcript.audioUrl
        : (transcript.audioStoragePath ??
              meeting.audioUrl ??
              meeting.audioStoragePath);
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: () async {
        context.read<MeetingProvider>().reload();
        await Future<void>.delayed(const Duration(milliseconds: 400));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: <Widget>[
          if (_busy) ...<Widget>[
            LinearProgressIndicator(minHeight: 3),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Text(
                  _busyLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Text(
            meeting.title,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${meeting.groupName} · ${AppDate.dateTime(meeting.scheduledAt)}',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              TagChip(
                label: transcript.source.label,
                icon: transcript.source == TranscriptSource.recorded
                    ? Icons.mic_none_rounded
                    : Icons.paste_rounded,
              ),
              TagChip(
                label: '${transcript.wordCount} words',
                color: AppColors.textSecondary,
                background: AppColors.surfaceMuted,
                icon: Icons.text_fields_rounded,
              ),
              TagChip(
                label: transcript.readingTimeLabel,
                color: AppColors.textSecondary,
                background: AppColors.surfaceMuted,
                icon: Icons.schedule_rounded,
              ),
              if (transcript.aiModel != null && transcript.aiModel!.isNotEmpty)
                TagChip(
                  label: transcript.aiModel!,
                  color: AppColors.info,
                  background: AppColors.infoLight,
                  icon: Icons.auto_awesome_outlined,
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (audio != null && audio.isNotEmpty) ...<Widget>[
            AudioPlayerCard(source: audio),
            const SizedBox(height: 16),
          ],
          if (meeting.needsReview)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: NoticeBanner(
                title: 'AI minutes are ready',
                icon: Icons.rate_review_outlined,
                color: AppColors.warning,
                background: AppColors.warningLight,
                message: 'Review the summary, decisions and action items before confirming them.',
                actionLabel: 'Review now',
                onAction: () => _openMinutes(context),
              ),
            ),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Expanded(
                      child: Text(
                        'Transcript',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy transcript',
                      onPressed: () => _copy(transcript),
                      icon: const Icon(Icons.copy_all_outlined, size: 19),
                    ),
                    IconButton(
                      tooltip: 'Edit and re-analyse',
                      onPressed: _busy
                          ? null
                          : () => _edit(meeting, transcript),
                      icon: const Icon(Icons.edit_outlined, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                SelectableText(
                  transcript.text,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          AppButton(
            label: 'Review AI minutes',
            icon: Icons.rate_review_outlined,
            onPressed: _busy ? null : () => _openMinutes(context),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Edit transcript and re-analyse',
            icon: Icons.refresh_rounded,
            variant: AppButtonVariant.outline,
            onPressed: _busy ? null : () => _edit(meeting, transcript),
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Add a different transcript',
            icon: Icons.paste_rounded,
            variant: AppButtonVariant.text,
            onPressed: _busy ? null : () => _paste(meeting),
          ),
        ],
      ),
    );
  }

  void _openMinutes(BuildContext context) {
    Navigator.of(context).pushNamed(
      AppRoutes.meetingReview,
      arguments: MeetingRouteArgs(meetingId: widget.args.meetingId),
    );
  }
}
