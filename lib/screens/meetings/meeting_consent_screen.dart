import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../models/meeting.dart';
import '../../providers/auth_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/avatars_and_chips.dart';

/// Records explicit consent before any audio is captured, and shows which
/// participants have already consented on their own device.
class MeetingConsentScreen extends StatefulWidget {
  const MeetingConsentScreen({super.key, required this.args});

  final MeetingFlowArgs args;

  @override
  State<MeetingConsentScreen> createState() => _MeetingConsentScreenState();
}

class _MeetingConsentScreenState extends State<MeetingConsentScreen> {
  late bool _agreed;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final String? uid = context.read<AuthProvider>().user?.uid;
    _agreed = uid != null && widget.args.meeting.hasConsentFrom(uid);
  }

  Future<void> _continue(Meeting meeting) async {
    final String? uid = context.read<AuthProvider>().user?.uid;
    if (uid == null) {
      showAppSnackBar(
        context,
        'Your session has expired. Sign in again.',
        isError: true,
      );
      return;
    }
    if (!_agreed) {
      showAppSnackBar(
        context,
        'Tick the consent box before recording.',
        isError: true,
      );
      return;
    }
    setState(() => _busy = true);
    final MeetingProvider provider = context.read<MeetingProvider>();

    final String? consentError = await provider.recordConsent(meeting, uid);
    if (!mounted) return;
    if (consentError != null) {
      setState(() => _busy = false);
      showAppSnackBar(context, consentError, isError: true);
      return;
    }

    final String? startError = await provider.startRecording(meeting);
    if (!mounted) return;
    setState(() => _busy = false);
    if (startError != null) {
      showAppSnackBar(context, startError, isError: true);
      return;
    }

    final List<String> consents = <String>[...meeting.consentUserIds];
    if (!consents.contains(uid)) consents.add(uid);
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.meetingRecording,
      arguments: MeetingFlowArgs(
        meeting: meeting.copyWith(
          status: MeetingStatus.recording,
          consentUserIds: consents,
          consentedAt: DateTime.now(),
        ),
        group: widget.args.group,
      ),
    );
  }

  Future<void> _cancel(Meeting meeting) async {
    final bool leave = await showConfirmDialog(
      context,
      title: 'Leave without recording?',
      message:
          'The meeting stays scheduled. You can start the recording later from the '
          'meeting screen.',
      confirmLabel: 'Leave',
      cancelLabel: 'Stay',
      icon: Icons.exit_to_app_rounded,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final MeetingProvider provider = context.read<MeetingProvider>();
    final String uid = context.watch<AuthProvider>().user?.uid ?? '';

    return StreamBuilder<Meeting?>(
      stream: provider.watchMeeting(widget.args.meeting.id),
      initialData: widget.args.meeting,
      builder: (BuildContext context, AsyncSnapshot<Meeting?> snapshot) {
        final Meeting meeting = snapshot.data ?? widget.args.meeting;
        return Scaffold(
          appBar: AppBar(title: const Text('Recording consent')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: <Widget>[
              const Text(
                'Before we record',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'Everyone in the room should know that the audio is recorded and processed '
                'by AI to draft the minutes.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(
                            Icons.mic_none_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                meeting.title,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${widget.args.group.name} · ${AppDate.dateTime(meeting.scheduledAt)}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1),
                    const SizedBox(height: 14),
                    const _ConsentPoint(
                      icon: Icons.storage_outlined,
                      text: 'Audio is stored securely and linked to this meeting only.',
                    ),
                    const _ConsentPoint(
                      icon: Icons.auto_awesome_outlined,
                      text: 'AI drafts a summary, decisions and action items from the transcript.',
                    ),
                    const _ConsentPoint(
                      icon: Icons.fact_check_outlined,
                      text: 'A person reviews and confirms the minutes before they become final.',
                    ),
                    const _ConsentPoint(
                      icon: Icons.delete_outline_rounded,
                      text: 'The organiser or a group admin can delete the recording later.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const NoticeBanner(
                title: 'Get everyone\'s agreement',
                icon: Icons.groups_2_outlined,
                message:
                    'Ask each participant to confirm on their own device. Their status '
                    'appears below, and recording can start once you have confirmed.',
              ),
              const SizedBox(height: 20),
              const SectionHeader(
                title: 'Participant consent',
                subtitle: 'Only people who agreed are marked as consented',
              ),
              AppCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: <Widget>[
                    if (meeting.participants.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No participants were added to this meeting.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    else
                      for (
                        int i = 0;
                        i < meeting.participants.length;
                        i++
                      ) ...<Widget>[
                        _participantRow(meeting, meeting.participants[i], uid),
                        if (i != meeting.participants.length - 1)
                          const Divider(height: 1),
                      ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: AppColors.primaryLight.withValues(alpha: 0.35),
                borderColor: AppColors.primary.withValues(alpha: 0.25),
                child: CheckboxListTile(
                  value: _agreed,
                  onChanged: _busy
                      ? null
                      : (bool? value) =>
                            setState(() => _agreed = value ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I agree that this meeting may be recorded and processed by AI.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'You can stop the recording at any time. Stopping deletes nothing; '
                      'discarding the recording removes the audio.',
                      style: TextStyle(fontSize: 11.5, height: 1.4),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              AppButton(
                label: 'Consent and start recording',
                icon: Icons.fiber_manual_record_rounded,
                loading: _busy,
                onPressed: _agreed && !_busy ? () => _continue(meeting) : null,
              ),
              const SizedBox(height: 4),
              AppButton(
                label: 'Not now',
                variant: AppButtonVariant.text,
                onPressed: _busy ? null : () => _cancel(meeting),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _participantRow(
    Meeting meeting,
    MeetingParticipant participant,
    String uid,
  ) {
    final bool consented = meeting.consentUserIds.contains(participant.userId);
    final bool isMe = participant.userId == uid;
    return ListTile(
      leading: MemberAvatar(name: participant.name),
      title: Text(
        isMe ? '${participant.name} (you)' : participant.name,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        participant.email.isEmpty ? 'Participant' : participant.email,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11.5),
      ),
      trailing: consented
          ? const TagChip(
              label: 'Consented',
              icon: Icons.check_circle_outline_rounded,
              color: AppColors.success,
              background: AppColors.successLight,
            )
          : const TagChip(
              label: 'Pending',
              icon: Icons.schedule_rounded,
              color: AppColors.warning,
              background: AppColors.warningLight,
            ),
    );
  }
}

class _ConsentPoint extends StatelessWidget {
  const _ConsentPoint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 16, color: AppColors.textTertiary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
