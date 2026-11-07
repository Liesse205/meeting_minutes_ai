import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../models/meeting.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/recording_controller.dart';
import '../../services/app_services.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/recording_waveform.dart';
import '../../widgets/state_views.dart';

/// Captures meeting audio with pause/resume, then hands the file to the
/// processing screen. Nothing is simulated: the elapsed time, amplitude and
/// file come from the recorder plugin.
class MeetingRecordingScreen extends StatefulWidget {
  const MeetingRecordingScreen({super.key, required this.args});

  final MeetingFlowArgs args;

  @override
  State<MeetingRecordingScreen> createState() => _MeetingRecordingScreenState();
}

class _MeetingRecordingScreenState extends State<MeetingRecordingScreen> {
  bool _started = false;
  bool _starting = false;
  bool _stopping = false;
  bool _cancelling = false;
  bool _autoStopTriggered = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (_starting) return;
    final RecordingController controller = context.read<RecordingController>();
    if (controller.isRecording) {
      setState(() {
        _started = true;
        _error = null;
      });
      return;
    }
    setState(() {
      _starting = true;
      _error = null;
    });
    final bool ok = await controller.start();
    if (!mounted) return;
    setState(() {
      _starting = false;
      _started = ok;
      _error = ok
          ? null
          : (controller.error ?? 'The microphone could not be started.');
    });
  }

  Future<void> _stop() async {
    if (_stopping) return;
    setState(() => _stopping = true);
    final RecordingController controller = context.read<RecordingController>();
    final String? path = await controller.stop();
    final int seconds = controller.elapsed.inSeconds;
    if (!mounted) return;
    if (path == null || path.isEmpty) {
      setState(() {
        _stopping = false;
        _error = 'The recording could not be saved. Please try again.';
      });
      return;
    }
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.meetingProcessing,
      arguments: ProcessingRouteArgs(
        meetingId: widget.args.meeting.id,
        groupId: widget.args.group.id,
        localFilePath: path,
        durationSeconds: seconds < 1 ? 1 : seconds,
      ),
    );
  }

  Future<void> _discard() async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Discard this recording?',
      message:
          'The audio and everything captured so far will be deleted. The meeting stays '
          'on the calendar and can be recorded again.',
      confirmLabel: 'Discard',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _cancelling = true);
    final RecordingController controller = context.read<RecordingController>();
    final MeetingProvider meetings = context.read<MeetingProvider>();
    await controller.cancel();
    final String? error = await meetings.cancelRecording(widget.args.meeting);
    if (!mounted) return;
    if (error != null) {
      setState(() => _cancelling = false);
      showAppSnackBar(context, error, isError: true);
      return;
    }
    showAppSnackBar(context, 'Recording discarded.');
    Navigator.of(context).pop();
  }

  Future<void> _pauseOrResume(RecordingController controller) async {
    if (controller.isPaused) {
      await controller.resume();
    } else {
      await controller.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    final RecordingController controller = context.watch<RecordingController>();
    final AppServices services = context.read<AppServices>();

    if (controller.isRecording &&
        !_autoStopTriggered &&
        controller.elapsed.inMinutes >= AppConfig.maxRecordingMinutes) {
      _autoStopTriggered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_stopping) _stop();
      });
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop && !_cancelling) _discard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Recording'),
          leading: IconButton(
            tooltip: 'Discard recording',
            onPressed: _cancelling ? null : _discard,
            icon: const Icon(Icons.close_rounded),
          ),
        ),
        body: SafeArea(
          child: AnimatedBuilder(
            animation: controller,
            builder: (BuildContext context, Widget? _) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      RecordingIndicator(
                        active: controller.isRecording && !controller.isPaused,
                      ),
                      const SizedBox(width: 8),
                      if (controller.isPaused)
                        const TagChip(
                          label: 'Paused',
                          icon: Icons.pause_rounded,
                          color: AppColors.warning,
                          background: AppColors.warningLight,
                        ),
                      const Spacer(),
                      const MeetingStatusChip(status: MeetingStatus.recording),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.args.meeting.title,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.args.group.name,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 30),
                  Center(
                    child: Text(
                      AppDate.duration(controller.elapsed),
                      style: const TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w300,
                        letterSpacing: -1.6,
                        fontFeatures: <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Center(
                    child: Text(
                      controller.isPaused
                          ? 'Recording paused'
                          : _started
                          ? 'Recording on this device'
                          : 'Preparing the microphone…',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 20,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: RecordingWaveform(
                      amplitude: controller.amplitude,
                      paused: controller.isPaused || !controller.isRecording,
                      height: 78,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: NoticeBanner(
                        title: 'Microphone unavailable',
                        icon: Icons.mic_off_outlined,
                        color: AppColors.error,
                        background: AppColors.errorLight,
                        message: _error!,
                      ),
                    ),
                  if (controller.permissionDenied)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: AppButton(
                        label: 'Open Android settings',
                        icon: Icons.settings_outlined,
                        variant: AppButtonVariant.outline,
                        onPressed: () async {
                          await openAppSettings();
                          if (mounted) _start();
                        },
                      ),
                    ),
                  if (!_started && !_starting)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: AppButton(
                        label: 'Try recording again',
                        icon: Icons.mic_none_rounded,
                        onPressed: _start,
                      ),
                    ),
                  if (_starting)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 14),
                      child: LoadingView(
                        message: 'Starting the recorder…',
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  AppCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Icon(
                          Icons.lock_outline_rounded,
                          size: 17,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            services.ai.canTranscribe
                                ? 'When you stop, the audio is uploaded privately and transcribed '
                                      'by the AI service. You can discard the recording at any time.'
                                : 'Speech-to-text is not configured in this build. When you stop, '
                                      'you can paste or type the transcript and the AI will still '
                                      'draft the minutes.',
                            style: const TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  AppButton(
                    label: 'Stop and generate minutes',
                    icon: Icons.stop_circle_outlined,
                    loading: _stopping,
                    onPressed: controller.isRecording && !_stopping
                        ? _stop
                        : null,
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    label: controller.isPaused
                        ? 'Resume recording'
                        : 'Pause recording',
                    icon: controller.isPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    variant: AppButtonVariant.outline,
                    onPressed: controller.isRecording && !_stopping
                        ? () => _pauseOrResume(controller)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  AppButton(
                    label: 'Discard recording',
                    variant: AppButtonVariant.text,
                    onPressed: _cancelling ? null : _discard,
                  ),
                  const SizedBox(height: 6),
                  const Center(
                    child: Text(
                      'Maximum recording length is ${AppConfig.maxRecordingMinutes} minutes.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
