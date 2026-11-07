import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_helpers.dart';
import '../../models/search_result.dart';
import '../../providers/search_provider.dart';
import '../../widgets/app_card.dart';
import '../../widgets/avatars_and_chips.dart';
import '../../widgets/state_views.dart';

/// Searches meeting titles, summaries, decisions, action items and transcripts.
/// Results are always limited to meetings the user can access.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  bool _withAi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SearchProvider>().clear();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    setState(() {});
    if (value.trim().isEmpty) {
      context.read<SearchProvider>().clear();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () {
      if (mounted) {
        context.read<SearchProvider>().search(
          value,
          withAi: _withAi && value.trim().length > 12,
        );
      }
    });
  }

  Future<void> _search(String value) async {
    _debounce?.cancel();
    FocusScope.of(context).unfocus();
    await context.read<SearchProvider>().search(
      value,
      withAi: _withAi && value.trim().length > 12,
    );
  }

  @override
  Widget build(BuildContext context) {
    final SearchProvider search = context.watch<SearchProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: <Widget>[
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            textCapitalization: TextCapitalization.none,
            onChanged: _onChanged,
            onSubmitted: _search,
            decoration: InputDecoration(
              hintText: 'Search meetings, decisions and tasks',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _controller.clear();
                        context.read<SearchProvider>().clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          if (search.supportsAiSearch)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _withAi,
              onChanged: (bool value) {
                setState(() => _withAi = value);
                if (_controller.text.trim().isNotEmpty) {
                  _search(_controller.text);
                }
              },
              title: const Text(
                'Ask AI for an answer',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Summarise what the matching meetings say. Keyword results still appear below.',
                style: TextStyle(fontSize: 11.5, height: 1.4),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text(
                'Keyword search runs on this device. AI answers require a configured '
                'Firebase + Gemini backend.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: AppColors.textTertiary,
                ),
              ),
            ),
          if (search.searching) ...<Widget>[
            const SizedBox(height: 14),
            const LinearProgressIndicator(minHeight: 3),
          ],
          const SizedBox(height: 12),
          if (!search.hasSearched)
            _suggestions(context)
          else if (search.error != null)
            ErrorStateView(
              title: 'Search failed',
              message: search.error!,
              padding: const EdgeInsets.symmetric(vertical: 24),
              onRetry: () => _search(_controller.text),
            )
          else if (!search.searching && search.results.isEmpty)
            const EmptyStateView(
              icon: Icons.search_off_rounded,
              title: 'No matching meetings',
              message:
                  'Try a different keyword, a person\'s name, or a phrase like "budget" '
                  'or "launch date".',
              compact: true,
            )
          else ...<Widget>[
            if (search.aiAnswer != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: AppCard(
                  color: AppColors.primaryLight.withValues(alpha: 0.45),
                  borderColor: AppColors.primary.withValues(alpha: 0.22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Row(
                        children: <Widget>[
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 17,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 7),
                          Text(
                            'AI answer',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        search.aiAnswer!.answer,
                        style: const TextStyle(fontSize: 13, height: 1.55),
                      ),
                      if (search.aiAnswer!.meetingIds.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          'Based on ${search.aiAnswer!.meetingIds.length} '
                          '${search.aiAnswer!.meetingIds.length == 1 ? 'meeting' : 'meetings'}. '
                          'Always check the source results below.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            Text(
              '${search.results.length} ${search.results.length == 1 ? 'meeting matches' : 'meetings match'} '
              '“${search.query}”',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            for (final SearchResult result in search.results)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ResultCard(result: result),
              ),
          ],
        ],
      ),
    );
  }

  Widget _suggestions(BuildContext context) {
    const List<String> examples = <String>[
      'launch date',
      'budget',
      'owner',
      'next steps',
      'blocked',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const EmptyStateView(
            icon: Icons.manage_search_rounded,
            title: 'Search your meeting knowledge',
            message:
                'Every summary, decision, action item and transcript you can access is '
                'searchable here.',
            compact: true,
          ),
          const SizedBox(height: 16),
          const Text(
            'Try',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String example in examples)
                ActionChip(
                  label: Text(example),
                  onPressed: () {
                    _controller.text = example;
                    setState(() {});
                    _search(example);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final SearchResult result;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => Navigator.of(context).pushNamed(
        AppRoutes.meetingDetails,
        arguments: MeetingRouteArgs(
          meetingId: result.meetingId,
          groupId: result.groupId,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  result.meetingTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              TagChip(
                label: result.bestMatchLabel,
                dense: true,
                color: AppColors.info,
                background: AppColors.infoLight,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${result.groupName} · ${AppDate.dayMonthYear(result.meetingDate)}',
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary,
            ),
          ),
          if (result.excerpt.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              result.excerpt,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: <Widget>[
              if (result.relatedDecisions.isNotEmpty)
                _meta(
                  Icons.gavel_rounded,
                  '${result.relatedDecisions.length} decisions',
                ),
              if (result.relatedActionItems.isNotEmpty)
                _meta(
                  Icons.checklist_rounded,
                  '${result.relatedActionItems.length} action items',
                ),
              _meta(
                Icons.auto_awesome_outlined,
                result.matchedFields
                    .map((SearchMatchField f) => f.label)
                    .take(2)
                    .join(', '),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 12, color: AppColors.textTertiary),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(fontSize: 10.5, color: AppColors.textTertiary),
        ),
      ],
    );
  }
}
