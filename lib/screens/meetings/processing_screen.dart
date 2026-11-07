import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/text_helpers.dart';
import '../../core/utils/validators.dart';
import '../../models/group.dart';
import '../../models/meeting.dart';
import '../../models/meeting_analysis.dart';
import '../../models/transcript.dart';
import '../../providers/processing_provider.dart';
import '../../services/app_services.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/state_views.dart';

/// Runs the upload → transcription → AI analysis pipeline and shows honest
/// progress for each stage. When audio transcription is unavailable (sandbox or
/// a failed job) the user can paste the real transcript and continue.
class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({super.key, required this.args});

  final ProcessingRouteArgs args;

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  final GlobalKey<FormState> _importFormKey = GlobalKey<FormState>();
  final TextEditingController _transcript = TextEditingController();

  Meeting? _meeting;
  Group? _group;
  bool _loading = true;
  bool _initialising = false;
  bool _started = false;
  bool _importing = false;
  String? _setupError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialise());
  }

  @override
  void dispose() {
    _transcript.dispose();
    super.dispose();
  }

  Future<void> _initialise() async {
    if (_initialising) return;
    _initialising = true;
    final AppServices services = context.read<AppServices>();
    try {
      final Meeting? meeting = await services.meetings.getMeeting(
        widget.args.meetingId,
      );
      if (meeting == null) {
        throw StateError('This meeting no longer exists.');
      }
      final Group? group = await services.groups.getGroup(widget.args.groupId);
      if (group == null) {
        throw StateError('The group for this meeting is not available.');
      }
      if (!mounted) return;
      setState(() {
        _meeting = meeting;
        _group = group;
        _loading = false;
      });
      await _run(meeting, group);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _setupError = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _run(Meeting meeting, Group group) async {
    if (_started) return;
    _started = true;
    final ProcessingProvider provider = context.read<ProcessingProvider>();
    provider.reset();

    if (widget.args.retryAnalysisOnly) {
      await provider.retryAnalysis(meeting: meeting, group: group);
      return;
    }
    if (widget.args.transcriptText != null) {
      await provider.analyseTranscriptText(
        meeting: meeting,
        group: group,
        text: widget.args.transcriptText!,
      );
      return;
    }
    await provider.processRecording(
      meeting: meeting,
      group: group,
      localFilePath:
          widget.args.localFilePath ?? meeting.audioStoragePath ?? '',
      durationSeconds: widget.args.durationSeconds > 0
          ? widget.args.durationSeconds
          : meeting.durationSeconds,
    );
  }

  Future<void> _importTranscript() async {
    final Meeting? meeting = _meeting;
    final Group? group = _group;
    if (meeting == null || group == null) return;
    if (!(_importFormKey.currentState?.validate() ?? false)) return;

    setState(() => _importing = true);
    final bool ok = await context
        .read<ProcessingProvider>()
        .analyseTranscriptText(
          meeting: meeting,
          group: group,
          text: _transcript.text,
        );
    if (!mounted) return;
    setState(() => _importing = false);
    if (ok) showAppSnackBar(context, 'Transcript saved and analysed.');
    FocusScope.of(context).unfocus();
  }

  Future<void> _retry() async {
    final Meeting? meeting = _meeting;
    final Group? group = _group;
    if (meeting == null || group == null) return;

    final ProcessingProvider provider = context.read<ProcessingProvider>();
    final AppServices services = context.read<AppServices>();
    setState(() => _importing = true);
    try {
      final Transcript? existing = await services.transcripts.get(meeting.id);
      if (existing != null && existing.text.trim().length >= 40) {
        await provider.retryAnalysis(meeting: meeting, group: group);
      } else {
        _started = false;
        await _run(meeting, group);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _goToReview() {
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.meetingReview,
      arguments: MeetingRouteArgs(
        meetingId: widget.args.meetingId,
        groupId: widget.args.groupId,
      ),
    );
  }

  void _goToTranscript() {
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.meetingTranscript,
      arguments: MeetingRouteArgs(
        meetingId: widget.args.meetingId,
        groupId: widget.args.groupId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ProcessingProvider provider = context.watch<ProcessingProvider>();
    final AppServices services = context.read<AppServices>();

    if (_loading) {
      return const Scaffold(
        body: LoadingView(message: 'Preparing the meeting…'),
      );
    }
    if (_setupError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Processing')),
        body: ErrorStateView(
          title: 'Could not start processing',
          message: _setupError!,
          onRetry: () {
            setState(() {
              _setupError = null;
              _loading = true;
              _initialising = false;
            });
            _initialise();
          },
        ),
      );
    }

    final bool running = provider.running;
    return PopScope(
      canPop: !running,
      child: Scaffold(
        appBar: AppBar(
          title: Text(provider.done ? 'Minutes drafted' : 'Processing'),
          automaticallyImplyLeading: !running,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
          children: <Widget>[
            Text(
              _meeting?.title ?? 'Meeting',
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _group?.name ?? '',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            if (provider.done)
              _successCard(context, provider)
            else if (provider.error != null)
              _failureCard(context, provider)
            else
              _progressCard(context, provider, services),
          ],
        ),
      ),
    );
  }

  Widget _progressCard(
    BuildContext context,
    ProcessingProvider provider,
    AppServices services,
  ) {
    final int currentStep = provider.progress >= AppConfigStep.analysis
        ? 2
        : provider.progress >= AppConfigStep.transcript
        ? 1
        : 0;
    return Column(
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Working on your minutes',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          provider.stage.isEmpty ? 'Starting…' : provider.stage,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${(provider.progress * 100).round()}%',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: provider.progress,
                  minHeight: 7,
                ),
              ),
              const SizedBox(height: 20),
              _ProgressStep(
                label: 'Upload the recording',
                caption: 'Stored privately for this meeting',
                state: currentStep > 0 ? _StepState.done : _StepState.active,
              ),
              _ProgressStep(
                label: 'Turn speech into a transcript',
                caption: services.ai.canTranscribe
                    ? 'Powered by ${services.ai.providerLabel}'
                    : 'Not available in this build — you can paste the transcript',
                state: currentStep > 1
                    ? _StepState.done
                    : currentStep == 1
                    ? _StepState.active
                    : _StepState.pending,
              ),
              _ProgressStep(
                label: 'Draft decisions and action items',
                caption:
                    'Owners and deadlines only when stated in the transcript',
                state: currentStep > 2
                    ? _StepState.done
                    : currentStep == 2
                    ? _StepState.active
                    : _StepState.pending,
              ),
              _ProgressStep(
                label: 'Save the draft for your review',
                caption: 'Nothing is final until an attendee confirms it',
                state: provider.progress >= 0.92
                    ? _StepState.active
                    : _StepState.pending,
                last: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const NoticeBanner(
          icon: Icons.lock_outline_rounded,
          message:
              'Keep this screen open while the AI works. If the app is closed, start '
              'processing again from the meeting.',
        ),
      ],
    );
  }

  Widget _failureCard(BuildContext context, ProcessingProvider provider) {
    final bool needsTranscript = provider.transcriptionUnavailable;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        NoticeBanner(
          title: needsTranscript
              ? 'Speech-to-text is not available'
              : 'Processing failed',
          icon: needsTranscript
              ? Icons.mic_off_outlined
              : Icons.error_outline_rounded,
          color: AppColors.error,
          background: AppColors.errorLight,
          message: provider.error ?? 'The meeting could not be processed.',
        ),
        const SizedBox(height: 16),
        if (needsTranscript) ...<Widget>[
          _importCard(
            context,
            intro: provider.canTranscribe
                ? 'The audio could not be transcribed. Paste the transcript below to continue.'
                : 'This build has no speech-to-text backend. Paste or type the transcript below '
                      'and the AI will draft the minutes from it.',
          ),
        ] else ...<Widget>[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Nothing was lost',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                const Text(
                  'The recording and any transcript are still saved. Try again, or paste a '
                  'corrected transcript.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                AppButton(
                  label: 'Try again',
                  icon: Icons.refresh_rounded,
                  loading: _importing,
                  onPressed: _retry,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _importCard(
            context,
            intro: 'Paste or correct the transcript instead.',
          ),
        ],
        const SizedBox(height: 10),
        AppButton(
          label: 'View transcript',
          variant: AppButtonVariant.outline,
          icon: Icons.article_outlined,
          onPressed: _goToTranscript,
        ),
      ],
    );
  }

  Widget _importCard(BuildContext context, {required String intro}) {
    return AppCard(
      child: Form(
        key: _importFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Use a transcript',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              intro,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _transcript,
              label: 'Transcript',
              hint:
                  'Alex: We agreed to move the launch to 14 March.\n'
                  'Maria: I will send the updated brief by Friday.',
              maxLines: 10,
              maxLength: 20000,
              validator: Validators.transcript,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 14),
            AppButton(
              label: 'Analyse this transcript',
              icon: Icons.auto_awesome_outlined,
              loading: _importing,
              onPressed: _importTranscript,
            ),
            const SizedBox(height: 8),
            const Text(
              'Tip: start lines with the speaker\'s name, e.g. "Maria: I will…", so owners '
              'can be matched to real participants.',
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _successCard(BuildContext context, ProcessingProvider provider) {
    final MeetingAnalysis? analysis = provider.analysis;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AppCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  color: AppColors.successLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.success,
                  size: 30,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'AI draft is ready',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                analysis == null
                    ? 'The draft was saved to this meeting.'
                    : '${TextHelpers.pluralise(analysis.decisions.length, 'decision')}, '
                          '${TextHelpers.pluralise(analysis.actionItems.length, 'action item')} and '
                          '${TextHelpers.pluralise(analysis.openQuestions.length, 'open question')} '
                          'were drafted from the transcript.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              AppButton(
                label: 'Review AI minutes',
                icon: Icons.rate_review_outlined,
                onPressed: _goToReview,
              ),
              const SizedBox(height: 8),
              AppButton(
                label: 'View transcript',
                variant: AppButtonVariant.outline,
                icon: Icons.article_outlined,
                onPressed: _goToTranscript,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const NoticeBanner(
          title: 'Check before confirming',
          icon: Icons.fact_check_outlined,
          color: AppColors.warning,
          background: AppColors.warningLight,
          message:
              'AI can mishear names, numbers and dates. Review every owner and deadline in '
              'the next step — nothing is final or shared until you confirm it.',
        ),
      ],
    );
  }
}

enum _StepState { pending, active, done }

class _ProgressStep extends StatelessWidget {
  const _ProgressStep({
    required this.label,
    required this.caption,
    required this.state,
    this.last = false,
  });

  final String label;
  final String caption;
  final _StepState state;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (state) {
      _StepState.done => AppColors.success,
      _StepState.active => AppColors.primary,
      _StepState.pending => AppColors.textTertiary,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Column(
          children: <Widget>[
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: state == _StepState.pending
                    ? AppColors.surfaceMuted
                    : color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: state == _StepState.done
                  ? const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: AppColors.success,
                    )
                  : state == _StepState.active
                  ? const SizedBox(
                      width: 10,
                      height: 10,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.circle_outlined,
                      size: 10,
                      color: AppColors.textTertiary,
                    ),
            ),
            if (!last)
              Container(
                width: 2,
                height: 34,
                color: state == _StepState.done
                    ? AppColors.successLight
                    : AppColors.border,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 1, bottom: last ? 0 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: state == _StepState.pending
                        ? AppColors.textSecondary
                        : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Progress thresholds shared with the stepper.
abstract final class AppConfigStep {
  static const double transcript = 0.55;
  static const double analysis = 0.92;
}
