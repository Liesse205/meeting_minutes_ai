import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/pickers.dart';
import '../../models/action_item.dart';
import '../../models/group.dart';
import '../../models/group_member.dart';
import '../../models/meeting.dart';
import '../../models/meeting_analysis.dart';
import '../../models/minutes_draft.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../services/app_services.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/member_picker.dart';
import '../../widgets/state_views.dart';

/// Attendee review: edit the AI draft, then confirm it to create the real
/// decisions and action items. Nothing is saved until "Confirm minutes".
class ReviewMinutesScreen extends StatefulWidget {
  const ReviewMinutesScreen({super.key, required this.args});

  final MeetingRouteArgs args;

  @override
  State<ReviewMinutesScreen> createState() => _ReviewMinutesScreenState();
}

class _ReviewMinutesScreenState extends State<ReviewMinutesScreen> {
  Meeting? _meeting;
  Group? _group;
  List<GroupMember> _members = const <GroupMember>[];
  MinutesDraft? _draft;

  bool _loading = true;
  bool _confirming = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final AppServices services = context.read<AppServices>();
    final GroupProvider groupProvider = context.read<GroupProvider>();
    try {
      final Meeting? meeting = await services.meetings.getMeeting(
        widget.args.meetingId,
      );
      if (meeting == null) throw StateError('This meeting no longer exists.');
      final Group? group = await services.groups.getGroup(meeting.groupId);
      List<GroupMember> members = const <GroupMember>[];
      if (group != null) {
        members = await groupProvider.membersOf(group.id);
      }
      if (!mounted) return;
      if (meeting.minutesConfirmed) {
        setState(() {
          _meeting = meeting;
          _group = group;
          _members = members;
          _loading = false;
        });
        return;
      }
      final Map<String, dynamic>? raw = meeting.analysisDraft;
      if (raw == null) {
        setState(() {
          _meeting = meeting;
          _group = group;
          _members = members;
          _loading = false;
        });
        return;
      }
      final MinutesDraft draft = MinutesDraft.fromAnalysis(
        MeetingAnalysis.fromMap(raw),
      );
      setState(() {
        _meeting = meeting;
        _group = group;
        _members = members;
        _draft = draft;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _editTextList(
    String title,
    List<String> values,
    int index, {
    required String hint,
  }) async {
    final String? result = await showTextPromptDialog(
      context,
      title: title,
      initialValue: values[index],
      hint: hint,
      maxLines: 3,
    );
    if (result == null || !mounted) return;
    setState(() {
      values[index] = result;
      _dirty = true;
    });
  }

  Future<void> _addText(
    String title,
    List<String> values, {
    required String hint,
  }) async {
    final String? result = await showTextPromptDialog(
      context,
      title: title,
      hint: hint,
      confirmLabel: 'Add',
      maxLines: 3,
    );
    if (result == null || !mounted) return;
    setState(() {
      values.add(result);
      _dirty = true;
    });
  }

  Future<void> _editSummary() async {
    final MinutesDraft? draft = _draft;
    if (draft == null) return;
    final String? result = await showTextPromptDialog(
      context,
      title: 'Edit summary',
      initialValue: draft.summary,
      hint: 'What happened in this meeting?',
      maxLines: 6,
      helperText: 'Aim for 2–5 sentences. The summary is shown on the meeting and in the PDF.',
    );
    if (result == null || !mounted) return;
    setState(() {
      draft.summary = result;
      _dirty = true;
    });
  }

  Future<void> _addActionItem() async {
    final MinutesDraft? draft = _draft;
    if (draft == null) return;
    final String? result = await showTextPromptDialog(
      context,
      title: 'Add action item',
      hint: 'Send the revised budget to finance',
      confirmLabel: 'Add',
      maxLines: 3,
    );
    if (result == null || !mounted) return;
    setState(() {
      draft.actionItems.add(ActionItemDraft(description: result));
      _dirty = true;
    });
  }

  Future<void> _editActionDescription(ActionItemDraft item) async {
    final String? result = await showTextPromptDialog(
      context,
      title: 'Edit action item',
      initialValue: item.description,
      hint: 'What needs to be done?',
      maxLines: 3,
    );
    if (result == null || !mounted) return;
    setState(() {
      item.description = result;
      _dirty = true;
    });
  }

  Future<void> _assignOwner(ActionItemDraft item) async {
    final OwnerChoice? choice = await showMemberPicker(
      context,
      members: _members,
      selectedId: item.ownerId,
    );
    if (choice == null || !mounted) return;
    setState(() {
      item.ownerId = choice.userId;
      item.ownerName = choice.member?.name;
      _dirty = true;
    });
  }

  Future<void> _pickDeadline(ActionItemDraft item) async {
    final DateTime now = DateTime.now();
    final DateTime? due = await pickDate(
      context,
      initial: item.dueDate ?? now.add(const Duration(days: 7)),
      first: DateTime(now.year - 1),
      last: DateTime(now.year + 5),
      helpText: 'Deadline',
    );
    if (due == null || !mounted) return;
    setState(() {
      item.dueDate = due;
      _dirty = true;
    });
  }

  Future<void> _confirm() async {
    final Meeting? meeting = _meeting;
    final Group? group = _group;
    final MinutesDraft? draft = _draft;
    if (meeting == null || group == null || draft == null) return;

    final String? validation = draft.validate();
    if (validation != null) {
      showAppSnackBar(context, validation, isError: true);
      return;
    }

    final int unassigned = draft.unassignedCount;
    final int noDeadline = draft.missingDeadlineCount;
    if (unassigned > 0 || noDeadline > 0) {
      final bool proceed = await showConfirmDialog(
        context,
        title: 'Confirm with missing details?',
        message:
            '${unassigned > 0 ? '$unassigned ${unassigned == 1 ? 'item has' : 'items have'} no owner' : ''}'
            '${unassigned > 0 && noDeadline > 0 ? ' and ' : ''}'
            '${noDeadline > 0 ? '$noDeadline ${noDeadline == 1 ? 'item has' : 'items have'} no deadline' : ''}. '
            'The AI did not find them in the transcript. You can confirm anyway and fill them '
            'in later, or go back and assign them now.',
        confirmLabel: 'Confirm anyway',
        cancelLabel: 'Keep editing',
        icon: Icons.warning_amber_rounded,
      );
      if (!proceed || !mounted) return;
    }

    setState(() => _confirming = true);
    final String? error = await context.read<MeetingProvider>().confirmMinutes(
      meeting: meeting,
      group: group,
      draft: draft,
    );
    if (!mounted) return;
    setState(() => _confirming = false);
    if (error != null) {
      showAppSnackBar(context, error, isError: true);
      return;
    }
    setState(() => _dirty = false);
    showAppSnackBar(context, 'Minutes confirmed and action items created.');
    Navigator.of(context).popUntil(
      (Route<dynamic> route) =>
          route.settings.name == AppRoutes.meetingDetails || route.isFirst,
    );
  }

  Future<void> _leave() async {
    if (_confirming) return;
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final bool leave = await showConfirmDialog(
      context,
      title: 'Discard your edits?',
      message: 'Your changes have not been confirmed. The AI draft will stay as it was.',
      confirmLabel: 'Discard edits',
      cancelLabel: 'Keep editing',
      destructive: true,
      icon: Icons.undo_rounded,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty && !_confirming,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Review minutes'),
          leading: IconButton(
            tooltip: 'Back',
            onPressed: _leave,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        ),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) return const LoadingView(message: 'Loading the AI draft…');
    if (_error != null) {
      return ErrorStateView(
        title: 'Draft unavailable',
        message: _error!,
        onRetry: () {
          setState(() {
            _loading = true;
            _error = null;
          });
          _load();
        },
      );
    }
    final Meeting meeting = _meeting!;
    if (meeting.minutesConfirmed) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: <Widget>[
          const EmptyStateView(
            icon: Icons.verified_outlined,
            title: 'Minutes already confirmed',
            message:
                'These minutes were reviewed and confirmed. Decisions and action items '
                'are now visible to the group.',
            compact: true,
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Open meeting',
            icon: Icons.event_note_outlined,
            onPressed: () => Navigator.of(context).pushReplacementNamed(
              AppRoutes.meetingDetails,
              arguments: MeetingRouteArgs(
                meetingId: meeting.id,
                groupId: meeting.groupId,
              ),
            ),
          ),
        ],
      );
    }

    final MinutesDraft? draft = _draft;
    if (draft == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: <Widget>[
          const EmptyStateView(
            icon: Icons.auto_awesome_outlined,
            title: 'No AI draft to review',
            message:
                'Generate the AI minutes from the transcript first, then come back to '
                'review and confirm them.',
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Open transcript',
            icon: Icons.article_outlined,
            onPressed: () => Navigator.of(context).pushReplacementNamed(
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
          '${_group?.name ?? meeting.groupName} · ${AppDate.dateTime(meeting.scheduledAt)}',
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        NoticeBanner(
          title: 'Review before confirming',
          icon: Icons.fact_check_outlined,
          color: AppColors.warning,
          background: AppColors.warningLight,
          message:
              'AI can mishear names, numbers and dates. Fix anything that is wrong. '
              'Changes are kept on this screen only until you confirm.'
              '${draft.notice == null ? '' : '\n\n${draft.notice!}'}',
        ),
        const SizedBox(height: 18),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Summary',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _confirming ? null : _editSummary,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Edit'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                draft.summary.trim().isEmpty
                    ? 'No summary yet. Tap Edit to write one.'
                    : draft.summary,
                style: const TextStyle(fontSize: 13.5, height: 1.55),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _listEditor(
          title: 'Discussion points',
          subtitle: 'Helpful context for people who missed the meeting',
          values: draft.keyPoints,
          hint: 'The team reviewed the launch plan',
          onAdd: () => _addText(
            'Add discussion point',
            draft.keyPoints,
            hint: 'What was discussed?',
          ),
          onEdit: (int index) => _editTextList(
            'Edit discussion point',
            draft.keyPoints,
            index,
            hint: 'What was discussed?',
          ),
          emptyLabel: 'No discussion points were extracted.',
        ),
        const SizedBox(height: 12),
        _listEditor(
          title: 'Decisions',
          subtitle: 'Confirmed decisions become part of the official minutes',
          values: draft.decisions,
          hint: 'The team agreed to move the launch to 14 March',
          icon: Icons.gavel_rounded,
          color: AppColors.info,
          onAdd: () => _addText(
            'Add decision',
            draft.decisions,
            hint: 'What was decided?',
          ),
          onEdit: (int index) => _editTextList(
            'Edit decision',
            draft.decisions,
            index,
            hint: 'What was decided?',
          ),
          emptyLabel:
              'No decisions were extracted. Add one if a decision was made.',
        ),
        const SizedBox(height: 18),
        SectionHeader(
          title: 'Action items',
          subtitle:
              '${draft.actionItems.length} proposed · ${draft.unassignedCount} unassigned · '
              '${draft.missingDeadlineCount} without a deadline',
          actionLabel: 'Add',
          onAction: _confirming ? null : _addActionItem,
        ),
        if (draft.actionItems.isEmpty)
          const EmptyStateView(
            icon: Icons.checklist_rounded,
            title: 'No action items yet',
            message:
                'Add the follow-up work agreed in the meeting, with an owner and deadline '
                'where possible.',
            compact: true,
          )
        else
          for (int i = 0; i < draft.actionItems.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _actionItemCard(draft.actionItems[i], i),
            ),
        const SizedBox(height: 6),
        _listEditor(
          title: 'Open questions',
          subtitle: 'Unresolved topics to carry into the next meeting',
          values: draft.openQuestions,
          hint: 'Do we have budget approval for the launch?',
          icon: Icons.help_outline_rounded,
          color: AppColors.warning,
          onAdd: () => _addText(
            'Add open question',
            draft.openQuestions,
            hint: 'What is unresolved?',
          ),
          onEdit: (int index) => _editTextList(
            'Edit open question',
            draft.openQuestions,
            index,
            hint: 'What is unresolved?',
          ),
          emptyLabel: 'No open questions were extracted.',
        ),
        const SizedBox(height: 24),
        AppButton(
          label: 'Confirm minutes',
          icon: Icons.check_circle_outline_rounded,
          loading: _confirming,
          onPressed: _confirming ? null : _confirm,
        ),
        const SizedBox(height: 8),
        const Center(
          child: Text(
            'Confirming creates the decisions and action items for everyone in the group.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: AppColors.textTertiary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _listEditor({
    required String title,
    required String subtitle,
    required List<String> values,
    required String hint,
    required VoidCallback onAdd,
    required ValueChanged<int> onEdit,
    required String emptyLabel,
    IconData icon = Icons.circle,
    Color color = AppColors.textTertiary,
  }) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Add',
                onPressed: _confirming ? null : onAdd,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 21),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (values.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                emptyLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textTertiary,
                  height: 1.4,
                ),
              ),
            )
          else
            for (int i = 0; i < values.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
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
                        values[i],
                        style: const TextStyle(fontSize: 13, height: 1.45),
                      ),
                    ),
                    InkWell(
                      onTap: _confirming ? null : () => onEdit(i),
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.edit_outlined,
                          size: 15,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _confirming
                          ? null
                          : () => setState(() {
                              values.removeAt(i);
                              _dirty = true;
                            }),
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.close_rounded,
                          size: 15,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _actionItemCard(ActionItemDraft item, int index) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: InkWell(
                  onTap: _confirming
                      ? null
                      : () => _editActionDescription(item),
                  child: Text(
                    item.description,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (item.fromAi)
                const Padding(
                  padding: EdgeInsets.only(left: 6, right: 2, top: 1),
                  child: TagChip(
                    label: 'AI',
                    icon: Icons.auto_awesome_rounded,
                    color: AppColors.primary,
                    background: AppColors.primaryLight,
                    dense: true,
                  ),
                ),
              IconButton(
                tooltip: 'Remove action item',
                visualDensity: VisualDensity.compact,
                onPressed: _confirming
                    ? null
                    : () => setState(() {
                        _draft!.actionItems.removeAt(index);
                        _dirty = true;
                      }),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ActionChip(
                avatar: const Icon(Icons.person_outline_rounded, size: 15),
                label: Text(
                  item.ownerLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: item.isUnassigned
                        ? AppColors.warning
                        : AppColors.textPrimary,
                  ),
                ),
                onPressed: _confirming ? null : () => _assignOwner(item),
              ),
              ActionChip(
                avatar: Icon(
                  item.dueDate == null
                      ? Icons.event_busy_outlined
                      : Icons.event_outlined,
                  size: 15,
                ),
                label: Text(
                  item.dueDate == null
                      ? 'No deadline'
                      : AppDate.dueLabel(item.dueDate),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: item.dueDate == null
                        ? AppColors.warning
                        : AppColors.textPrimary,
                  ),
                ),
                onPressed: _confirming ? null : () => _pickDeadline(item),
              ),
              if (item.dueDate != null)
                ActionChip(
                  avatar: const Icon(Icons.clear_rounded, size: 14),
                  label: const Text(
                    'Clear date',
                    style: TextStyle(fontSize: 12),
                  ),
                  onPressed: _confirming
                      ? null
                      : () => setState(() {
                          item.dueDate = null;
                          _dirty = true;
                        }),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              const Text(
                'Status',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const Spacer(),
              DropdownButton<ActionStatus>(
                value: item.status,
                underline: const SizedBox.shrink(),
                isDense: true,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
                onChanged: _confirming
                    ? null
                    : (ActionStatus? value) {
                        if (value == null) return;
                        setState(() {
                          item.status = value;
                          _dirty = true;
                        });
                      },
                items: <DropdownMenuItem<ActionStatus>>[
                  for (final ActionStatus status in ActionStatus.values)
                    DropdownMenuItem<ActionStatus>(
                      value: status,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            status == ActionStatus.done
                                ? Icons.check_circle_rounded
                                : status == ActionStatus.inProgress
                                ? Icons.timelapse_rounded
                                : Icons.radio_button_unchecked,
                            size: 16,
                            color: ActionStatusChip.colorsFor(status).$1,
                          ),
                          const SizedBox(width: 6),
                          Text(status.label),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
