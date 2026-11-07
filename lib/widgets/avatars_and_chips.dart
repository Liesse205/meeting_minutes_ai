import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/text_helpers.dart';
import '../models/action_item.dart';
import '../models/group_member.dart';
import '../models/meeting.dart';

/// Initials avatar with a deterministic colour per member.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.showBorder = false,
  });

  final String name;
  final double size;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final Color color = AppColors.avatarColorFor(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: showBorder
            ? Border.all(color: color.withValues(alpha: 0.35), width: 1.4)
            : null,
      ),
      child: Text(
        TextHelpers.initials(name),
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// Overlapping avatars for participants / members.
class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.names,
    this.size = 30,
    this.max = 4,
  });

  final List<String> names;
  final double size;
  final int max;

  @override
  Widget build(BuildContext context) {
    final List<String> shown = names.take(max).toList();
    final int extra = names.length - shown.length;
    return SizedBox(
      height: size,
      width:
          size +
          (shown.length - 1).clamp(0, max) * (size * 0.62) +
          (extra > 0 ? size * 0.7 : 0),
      child: Stack(
        children: <Widget>[
          for (int i = 0; i < shown.length; i++)
            Positioned(
              left: i * size * 0.62,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: MemberAvatar(name: shown[i], size: size - 4),
              ),
            ),
          if (extra > 0)
            Positioned(
              left: shown.length * size * 0.62,
              child: Container(
                height: size - 4,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: AppColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: Text(
                  '+$extra',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip({
    super.key,
    required this.label,
    this.icon,
    this.color = AppColors.primary,
    this.background = AppColors.primaryLight,
    this.dense = false,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color background;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 7 : 9,
        vertical: dense ? 3 : 4.5,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: dense ? 11 : 12.5, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: dense ? 10.5 : 11.5,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class ActionStatusChip extends StatelessWidget {
  const ActionStatusChip({super.key, required this.status, this.dense = true});

  final ActionStatus status;
  final bool dense;

  static (Color, Color) colorsFor(ActionStatus status) {
    switch (status) {
      case ActionStatus.open:
        return (AppColors.info, AppColors.infoLight);
      case ActionStatus.inProgress:
        return (AppColors.warning, AppColors.warningLight);
      case ActionStatus.done:
        return (AppColors.success, AppColors.successLight);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (Color color, Color background) = colorsFor(status);
    return TagChip(
      label: status.label,
      color: color,
      background: background,
      dense: dense,
      icon: status == ActionStatus.done
          ? Icons.check_circle_outline
          : status == ActionStatus.inProgress
          ? Icons.timelapse_rounded
          : Icons.radio_button_unchecked,
    );
  }
}

class MeetingStatusChip extends StatelessWidget {
  const MeetingStatusChip({super.key, required this.status});

  final MeetingStatus status;

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case MeetingStatus.scheduled:
        return const TagChip(
          label: 'Scheduled',
          icon: Icons.event_outlined,
          color: AppColors.info,
          background: AppColors.infoLight,
        );
      case MeetingStatus.recording:
        return const TagChip(
          label: 'Recording',
          icon: Icons.fiber_manual_record,
          color: AppColors.error,
          background: AppColors.errorLight,
        );
      case MeetingStatus.processing:
        return const TagChip(
          label: 'Processing',
          icon: Icons.auto_awesome,
          color: AppColors.warning,
          background: AppColors.warningLight,
        );
      case MeetingStatus.completed:
        return const TagChip(
          label: 'Completed',
          icon: Icons.check_rounded,
          color: AppColors.success,
          background: AppColors.successLight,
        );
    }
  }
}

class RoleBadge extends StatelessWidget {
  const RoleBadge({super.key, required this.role, this.dense = true});

  final GroupRole role;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    switch (role) {
      case GroupRole.owner:
        return TagChip(
          label: 'Owner',
          dense: dense,
          color: AppColors.primaryDark,
          background: AppColors.primaryLight,
        );
      case GroupRole.admin:
        return TagChip(
          label: 'Admin',
          dense: dense,
          color: const Color(0xFF7C3AED),
          background: const Color(0xFFEDE9FE),
        );
      case GroupRole.member:
        return TagChip(
          label: 'Member',
          dense: dense,
          color: AppColors.textSecondary,
          background: AppColors.surfaceMuted,
        );
    }
  }
}
