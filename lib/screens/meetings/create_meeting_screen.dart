import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../core/utils/pickers.dart';
import '../../core/utils/validators.dart';
import '../../models/action_item.dart';
import '../../models/app_user.dart';
import '../../models/group.dart';
import '../../models/group_member.dart';
import '../../models/meeting.dart';
import '../../providers/auth_provider.dart';
import '../../providers/group_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../providers/profile_provider.dart';
import '../../widgets/action_item_tile.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/state_views.dart';

/// Schedules a meeting and picks the participants who will be recorded.
class CreateMeetingScreen extends StatefulWidget {
  const CreateMeetingScreen({super.key, this.initialGroupId});

  final String? initialGroupId;

  @override
  State<CreateMeetingScreen> createState() => _CreateMeetingScreenState();
}

class _CreateMeetingScreenState extends State<CreateMeetingScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();

  Group? _group;
  List<GroupMember> _members = const <GroupMember>[];
  Set<String> _selectedUserIds = <String>{};
  List<ActionItem> _carryover = const <ActionItem>[];
  DateTime _date = DateTime.now().add(const Duration(hours: 1));
  TimeOfDay _time = TimeOfDay.fromDateTime(
    DateTime.now().add(const Duration(hours: 1)),
  );

  bool _loadingMembers = false;
  bool _loadingCarryover = false;
  bool _creating = false;
  bool _autoSelectDone = false;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  /// Runs after the groups stream has data, so an initial group can be
  /// preselected when the screen is opened from a group or the dashboard.
  void _maybeAutoSelect(GroupProvider groups) {
    if (_autoSelectDone || groups.loading) return;
    _autoSelectDone = true;
    final Group? initial =
        (widget.initialGroupId == null
            ? null
            : groups.byId(widget.initialGroupId!)) ??
        (groups.groups.length == 1 ? groups.groups.first : null);
    if (initial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectGroup(initial);
      });
    }
  }

  Future<void> _selectGroup(Group group) async {
    setState(() {
      _group = group;
      _members = const <GroupMember>[];
      _selectedUserIds = <String>{};
      _carryover = const <ActionItem>[];
      _loadingMembers = true;
      _loadingCarryover = true;
    });
    final GroupProvider groups = context.read<GroupProvider>();
    final MeetingProvider meetings = context.read<MeetingProvider>();
    final List<GroupMember> members = await groups.membersOf(group.id);
    final List<ActionItem> carryover = await meetings.carriedOver(group.id);
    if (!mounted) return;
    setState(() {
      _members = members;
      _selectedUserIds = members.map((GroupMember m) => m.userId).toSet();
      _carryover = carryover;
      _loadingMembers = false;
      _loadingCarryover = false;
    });
  }

  Future<void> _showGroupPicker(GroupProvider groups) async {
    final Group? chosen = await showModalBottomSheet<Group>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text(
                'Choose a group',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'Only members of this group can access the meeting.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: <Widget>[
                    for (final Group group in groups.groups)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.groups_2_outlined,
                            color: AppColors.primary,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          group.name,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${group.memberCount} member${group.memberCount == 1 ? '' : 's'}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: _group?.id == group.id
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.primary,
                                size: 21,
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(group),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted && chosen.id != _group?.id) {
      await _selectGroup(chosen);
    }
  }

  Future<void> _pickSchedule() async {
    final DateTime? date = await pickDate(
      context,
      initial: _date,
      helpText: 'Meeting date',
    );
    if (date == null || !mounted) return;
    final TimeOfDay? time = await pickTime(
      context,
      initial: _time,
      helpText: 'Meeting start time',
    );
    if (time == null || !mounted) return;
    setState(() {
      _date = date;
      _time = time;
    });
  }

  Future<void> _createMeeting() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final Group? group = _group;
    if (group == null) {
      showAppSnackBar(
        context,
        'Choose a group for this meeting.',
        isError: true,
      );
      return;
    }
    if (_members.isNotEmpty && _selectedUserIds.isEmpty) {
      showAppSnackBar(
        context,
        'Select at least one participant.',
        isError: true,
      );
      return;
    }

    final AppUser? user =
        context.read<ProfileProvider>().profile ??
        context.read<AuthProvider>().user;
    if (user == null) {
      showAppSnackBar(
        context,
        'Your profile is not available. Sign in again.',
        isError: true,
      );
      return;
    }

    setState(() => _creating = true);
    final Meeting? meeting = await context
        .read<MeetingProvider>()
        .createMeeting(
          group: group,
          createdBy: user,
          title: _title.text,
          description: _description.text,
          scheduledAt: combineDateAndTime(_date, _time),
          participants: _members
              .where((GroupMember m) => _selectedUserIds.contains(m.userId))
              .toList(),
        );
    if (!mounted) return;
    setState(() => _creating = false);
    if (meeting == null) {
      showAppSnackBar(
        context,
        context.read<MeetingProvider>().error ??
            'The meeting could not be created.',
        isError: true,
      );
      return;
    }
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.meetingConsent,
      arguments: MeetingFlowArgs(meeting: meeting, group: group),
    );
  }

  @override
  Widget build(BuildContext context) {
    final GroupProvider groups = context.watch<GroupProvider>();
    _maybeAutoSelect(groups);

    return Scaffold(
      appBar: AppBar(title: const Text('New meeting')),
      body: groups.loading && groups.groups.isEmpty
          ? const LoadingView(message: 'Loading your groups…')
          : groups.groups.isEmpty
          ? EmptyStateView(
              icon: Icons.groups_2_outlined,
              title: 'Create a group first',
              message:
                  'Meetings are shared with a group. Create one, invite your team, '
                  'then schedule the meeting.',
              actionLabel: 'Create a group',
              onAction: () =>
                  Navigator.of(context).pushNamed(AppRoutes.createGroup),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: <Widget>[
                  const Text(
                    'Meeting details',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Invite the people who are in the room. The AI can only assign an owner '
                    'to someone listed here.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _GroupField(
                    group: _group,
                    groups: groups.groups,
                    onTap: () => _showGroupPicker(groups),
                  ),
                  const SizedBox(height: 18),
                  AppTextField(
                    controller: _title,
                    label: 'Meeting title',
                    hint: 'Weekly product sync',
                    prefixIcon: Icons.title_rounded,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    validator: Validators.meetingTitle,
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _description,
                    label: 'Agenda or description (optional)',
                    hint: 'What will the team discuss?',
                    maxLines: 3,
                    maxLength: 500,
                    textCapitalization: TextCapitalization.sentences,
                    validator: (String? value) => Validators.optionalMaxLength(
                      value,
                      500,
                      field: 'Description',
                    ),
                  ),
                  const SizedBox(height: 6),
                  AppCard(
                    onTap: _pickSchedule,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.schedule_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Text(
                                'Date and time',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${AppDate.fullDate(_date)} · ${_time.format(context)}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.edit_calendar_outlined,
                          size: 18,
                          color: AppColors.textTertiary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SectionHeader(
                    title: 'Participants',
                    subtitle: _members.isEmpty
                        ? 'Only group members can be added.'
                        : '${_selectedUserIds.length} of ${_members.length} selected',
                    actionLabel: _members.isEmpty
                        ? null
                        : (_selectedUserIds.length == _members.length
                              ? 'Clear'
                              : 'Select all'),
                    onAction: _members.isEmpty
                        ? null
                        : () => setState(() {
                            _selectedUserIds =
                                _selectedUserIds.length == _members.length
                                ? <String>{}
                                : _members
                                      .map((GroupMember m) => m.userId)
                                      .toSet();
                          }),
                  ),
                  if (_loadingMembers)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: LoadingView(
                        message: 'Loading members…',
                        padding: EdgeInsets.zero,
                      ),
                    )
                  else if (_members.isEmpty)
                    AppCard(
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.person_outline_rounded,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'No member records were found for this group. You will be added '
                              'as the only participant.',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: <Widget>[
                          for (int i = 0; i < _members.length; i++) ...<Widget>[
                            CheckboxListTile(
                              value: _selectedUserIds.contains(
                                _members[i].userId,
                              ),
                              onChanged: (bool? selected) {
                                setState(() {
                                  if (selected ?? false) {
                                    _selectedUserIds.add(_members[i].userId);
                                  } else {
                                    _selectedUserIds.remove(_members[i].userId);
                                  }
                                });
                              },
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              secondary: RoleBadge(role: _members[i].role),
                              title: Text(
                                _members[i].name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                _members[i].email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                            if (i != _members.length - 1)
                              const Divider(height: 1),
                          ],
                        ],
                      ),
                    ),
                  if (_loadingCarryover) ...<Widget>[
                    const SizedBox(height: 22),
                    const LoadingView(message: 'Checking unfinished work…'),
                  ] else if (_carryover.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 22),
                    SectionHeader(
                      title: 'Carried over from earlier meetings',
                      subtitle:
                          '${_carryover.length} unfinished '
                          '${_carryover.length == 1 ? 'item stays' : 'items stay'} open and '
                          'will be reviewed with this meeting',
                    ),
                    for (final ActionItem item in _carryover.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: ActionItemTile(
                          item: item,
                          showOwner: true,
                          showMeeting: true,
                        ),
                      ),
                    if (_carryover.length > 5)
                      Text(
                        '+${_carryover.length - 5} more unfinished '
                        '${_carryover.length - 5 == 1 ? 'item' : 'items'}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                  const SizedBox(height: 22),
                  const NoticeBanner(
                    title: 'How the AI works',
                    icon: Icons.auto_awesome_outlined,
                    message:
                        'After recording, AI drafts a summary, decisions and action items '
                        'from the transcript. It never invents owners or deadlines — anything '
                        'unclear stays unassigned until you review it.',
                  ),
                  const SizedBox(height: 22),
                  AppButton(
                    label: 'Continue to consent',
                    icon: Icons.arrow_forward_rounded,
                    loading: _creating,
                    onPressed: _createMeeting,
                  ),
                  const SizedBox(height: 8),
                  const Center(
                    child: Text(
                      'Next: everyone confirms the recording notice.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _GroupField extends StatelessWidget {
  const _GroupField({
    required this.group,
    required this.groups,
    required this.onTap,
  });

  final Group? group;
  final List<Group> groups;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.groups_2_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Group',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  group?.name ?? 'Choose a group',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: group == null
                        ? AppColors.textTertiary
                        : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: AppColors.textTertiary,
          ),
        ],
      ),
    );
  }
}
