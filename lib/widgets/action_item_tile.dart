import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/date_helpers.dart';
import '../models/action_item.dart';
import 'avatars_and_chips.dart';

/// A compact, tappable action item row with an inline status toggle.
class ActionItemTile extends StatelessWidget {
  const ActionItemTile({
    super.key,
    required this.item,
    this.onTap,
    this.onToggleDone,
    this.showMeeting = true,
    this.showOwner = true,
  });

  final ActionItem item;
  final VoidCallback? onTap;
  final VoidCallback? onToggleDone;
  final bool showMeeting;
  final bool showOwner;

  @override
  Widget build(BuildContext context) {
    final bool overdue = item.isOverdue;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: overdue
              ? AppColors.error.withValues(alpha: 0.28)
              : AppColors.border,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                InkResponse(
                  onTap: onToggleDone,
                  radius: 22,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      item.isDone
                          ? Icons.check_circle_rounded
                          : item.status == ActionStatus.inProgress
                          ? Icons.timelapse_rounded
                          : Icons.radio_button_unchecked,
                      size: 23,
                      color: item.isDone
                          ? AppColors.success
                          : item.status == ActionStatus.inProgress
                          ? AppColors.warning
                          : AppColors.textTertiary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        item.description,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: item.isDone
                              ? FontWeight.w500
                              : FontWeight.w600,
                          color: item.isDone
                              ? AppColors.textSecondary
                              : AppColors.textPrimary,
                          decoration: item.isDone
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: AppColors.textTertiary,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                overdue
                                    ? Icons.error_outline
                                    : Icons.event_outlined,
                                size: 13,
                                color: overdue
                                    ? AppColors.error
                                    : AppColors.textTertiary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                AppDate.dueLabel(item.dueDate),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: overdue
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: overdue
                                      ? AppColors.error
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          if (showOwner)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                MemberAvatar(name: item.ownerLabel, size: 18),
                                const SizedBox(width: 5),
                                Text(
                                  item.ownerLabel,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          if (showMeeting && item.meetingTitle.isNotEmpty)
                            TagChip(
                              label: item.meetingTitle,
                              dense: true,
                              color: AppColors.textSecondary,
                              background: AppColors.surfaceMuted,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                ActionStatusChip(status: item.status),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
