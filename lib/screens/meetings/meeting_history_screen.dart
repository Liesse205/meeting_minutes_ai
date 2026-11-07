import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../models/action_item.dart';
import '../../models/meeting.dart';
import '../../providers/action_item_provider.dart';
import '../../providers/meeting_provider.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/meeting_card.dart';
import '../../widgets/state_views.dart';

/// Chronological archive of the user's meetings, grouped by month.
class MeetingHistoryScreen extends StatefulWidget {
  const MeetingHistoryScreen({super.key});

  @override
  State<MeetingHistoryScreen> createState() => _MeetingHistoryScreenState();
}

class _MeetingHistoryScreenState extends State<MeetingHistoryScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final MeetingProvider meetingProvider = context.watch<MeetingProvider>();
    final ActionItemProvider taskProvider = context.watch<ActionItemProvider>();

    final String query = _query.trim().toLowerCase();
    final List<Meeting> meetings =
        meetingProvider.meetings
            .where((Meeting m) => !m.isProcessing || m.isCompleted)
            .where(
              (Meeting m) => query.isEmpty
                  ? true
                  : m.title.toLowerCase().contains(query) ||
                        m.groupName.toLowerCase().contains(query) ||
                        m.summary.toLowerCase().contains(query),
            )
            .toList()
          ..sort(
            (Meeting a, Meeting b) => b.scheduledAt.compareTo(a.scheduledAt),
          );

    final Map<String, List<Meeting>> byMonth = <String, List<Meeting>>{};
    for (final Meeting meeting in meetings) {
      byMonth
          .putIfAbsent(
            AppDate.monthYear(meeting.scheduledAt),
            () => <Meeting>[],
          )
          .add(meeting);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Meeting history')),
      body: meetingProvider.loading && meetingProvider.meetings.isEmpty
          ? const LoadingView(message: 'Loading history…')
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: <Widget>[
                AppTextField(
                  controller: _search,
                  label: 'Search history',
                  hint: 'Search by title, group or summary',
                  prefixIcon: Icons.search_rounded,
                  onChanged: (String value) => setState(() => _query = value),
                  textCapitalization: TextCapitalization.none,
                ),
                const SizedBox(height: 16),
                if (meetings.isEmpty)
                  EmptyStateView(
                    icon: Icons.history_rounded,
                    title: query.isEmpty
                        ? 'No meeting history yet'
                        : 'No matches',
                    message: query.isEmpty
                        ? 'Recorded and scheduled meetings will be listed here, grouped by month.'
                        : 'Try a different title, group name or summary keyword.',
                    compact: true,
                  )
                else
                  for (final MapEntry<String, List<Meeting>> entry
                      in byMonth.entries) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 10),
                      child: Row(
                        children: <Widget>[
                          Text(
                            entry.key,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(100),
                            ),
                            child: Text(
                              '${entry.value.length}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(left: 10),
                              child: Divider(height: 1),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (final Meeting meeting in entry.value)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: MeetingCard(
                          meeting: meeting,
                          actionItemCount: taskProvider
                              .forMeeting(meeting.id)
                              .length,
                          outstandingCount: taskProvider
                              .forMeeting(meeting.id)
                              .where((ActionItem item) => !item.isDone)
                              .length,
                          onTap: () => Navigator.of(context).pushNamed(
                            AppRoutes.meetingDetails,
                            arguments: MeetingRouteArgs(
                              meetingId: meeting.id,
                              groupId: meeting.groupId,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                if (meetings.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: AppCard(
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: AppColors.textTertiary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Showing ${meetings.length} of ${meetingProvider.meetings.length} meetings '
                              'you have access to.',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
