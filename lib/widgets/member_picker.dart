import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../models/action_item.dart';
import '../models/group_member.dart';
import 'avatars_and_chips.dart';

/// Bottom sheet that lets the user assign an owner. Returns `null` when the
/// sheet is dismissed, and an [OwnerChoice] (possibly "unassigned") otherwise.
class OwnerChoice {
  const OwnerChoice({this.member});

  /// `null` means explicitly unassigned.
  final GroupMember? member;

  String get label => member?.name ?? 'Unassigned';
  String? get userId => member?.userId;
}

Future<OwnerChoice?> showMemberPicker(
  BuildContext context, {
  required List<GroupMember> members,
  String? selectedId,
  bool allowUnassigned = true,
}) {
  return showModalBottomSheet<OwnerChoice>(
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
              'Assign owner',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Only people in this group can own a task.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            if (members.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'No members are available in this group yet.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: <Widget>[
                  if (allowUnassigned)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person_off_outlined,
                          size: 19,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      title: const Text(
                        'Unassigned',
                        style: TextStyle(fontSize: 14.5),
                      ),
                      subtitle: const Text(
                        'No owner is named in the minutes',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      trailing: selectedId == null
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.primary,
                              size: 21,
                            )
                          : null,
                      onTap: () =>
                          Navigator.of(context).pop(const OwnerChoice()),
                    ),
                  for (final GroupMember member in members)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: MemberAvatar(name: member.name),
                      title: Text(
                        member.name,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        member.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: selectedId == member.userId
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: AppColors.primary,
                              size: 21,
                            )
                          : RoleBadge(role: member.role),
                      onTap: () =>
                          Navigator.of(context)
                              .pop(OwnerChoice(member: member)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Small segmented status control with permission-aware disabled state.
class StatusSelector extends StatelessWidget {
  const StatusSelector({
    super.key,
    required this.status,
    required this.onChanged,
    this.enabled = true,
    this.showLabels = true,
  });

  final ActionStatus status;
  final ValueChanged<ActionStatus>? onChanged;
  final bool enabled;
  final bool showLabels;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<ActionStatus>(
      segments: <ButtonSegment<ActionStatus>>[
        for (final ActionStatus value in ActionStatus.values)
          ButtonSegment<ActionStatus>(
            value: value,
            label: showLabels ? Text(value.label) : null,
            icon: Icon(
              value == ActionStatus.open
                  ? Icons.radio_button_unchecked
                  : value == ActionStatus.inProgress
                  ? Icons.timelapse_rounded
                  : Icons.check_circle_outline,
              size: 16,
            ),
          ),
      ],
      selected: <ActionStatus>{status},
      onSelectionChanged: enabled && onChanged != null
          ? (Set<ActionStatus> values) => onChanged!(values.first)
          : null,
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        textStyle: const WidgetStatePropertyAll<TextStyle>(
          TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
