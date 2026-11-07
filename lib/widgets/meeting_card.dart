import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/utils/date_helpers.dart';
import '../models/meeting.dart';
import 'avatars_and_chips.dart';

class MeetingCard extends StatelessWidget {
  const MeetingCard({
    super.key,
    required this.meeting,
    this.onTap,
    this.actionItemCount = 0,
    this.outstandingCount = 0,
    this.showGroup = true,
  });

  final Meeting meeting;
  final VoidCallback? onTap;
  final int actionItemCount;
  final int outstandingCount;
  final bool showGroup;

  @override
  Widget build(BuildContext context) {
    final bool needsReview = meeting.needsReview;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.graphic_eq_rounded,
                        color: AppColors.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            meeting.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: <Widget>[
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 12,
                                color: AppColors.textTertiary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${AppDate.dayMonthYear(meeting.scheduledAt)} · ${AppDate.time(meeting.scheduledAt)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    MeetingStatusChip(status: meeting.status),
                  ],
                ),
                if (showGroup && meeting.groupName.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      const Icon(
                        Icons.groups_2_outlined,
                        size: 14,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          meeting.groupName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      AvatarStack(
                        names: meeting.participants
                            .map((MeetingParticipant p) => p.name)
                            .toList(),
                        size: 26,
                      ),
                    ],
                  ),
                ],
                if (needsReview) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warningLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      children: <Widget>[
                        Icon(
                          Icons.rate_review_outlined,
                          size: 15,
                          color: Color(0xFF92400E),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'AI minutes are ready for review',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (actionItemCount > 0) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      _meta(
                        Icons.checklist_rounded,
                        '$actionItemCount action${actionItemCount == 1 ? '' : 's'}',
                      ),
                      if (outstandingCount > 0) ...<Widget>[
                        const SizedBox(width: 12),
                        _meta(
                          Icons.pending_actions_outlined,
                          '$outstandingCount outstanding',
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _meta(IconData icon, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Icon(icon, size: 13, color: AppColors.textTertiary),
      const SizedBox(width: 4),
      Text(
        text,
        style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
      ),
    ],
  );
}
