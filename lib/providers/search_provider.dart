import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../models/search_result.dart';
import '../services/ai/meeting_ai_service.dart';
import '../services/app_services.dart';

/// Runs meeting search (keyword baseline + optional Gemini answer).
class SearchProvider extends ChangeNotifier {
  SearchProvider(this._services);

  final AppServices _services;

  String _query = '';
  List<SearchResult> _results = const <SearchResult>[];
  bool _searching = false;
  String? _error;
  AiSearchAnswer? _aiAnswer;
  bool _aiRequested = false;

  String get query => _query;
  List<SearchResult> get results => _results;
  bool get searching => _searching;
  String? get error => _error;
  AiSearchAnswer? get aiAnswer => _aiAnswer;
  bool get aiRequested => _aiRequested;
  bool get supportsAiSearch => !_services.isSandbox;
  bool get hasSearched => _query.trim().isNotEmpty;

  Future<void> search(String query, {bool withAi = false}) async {
    final String trimmed = query.trim();
    _query = trimmed;
    _aiRequested = withAi;
    _aiAnswer = null;
    _error = null;
    if (trimmed.isEmpty) {
      _results = const <SearchResult>[];
      notifyListeners();
      return;
    }
    _searching = true;
    notifyListeners();
    try {
      final String? uid = _services.auth.currentUser?.uid;
      if (uid == null) {
        throw const AppException('Please sign in to search your meetings.');
      }
      _results = await _services.search.search(query: trimmed, uid: uid);

      if (withAi && supportsAiSearch && _results.isNotEmpty) {
        _aiAnswer = await _services.ai.semanticSearch(
          query: trimmed,
          context: _services.search.buildAiContext(_results),
        );
      }
      _error = null;
    } catch (error) {
      _error = describeError(error);
      _results = const <SearchResult>[];
    } finally {
      _searching = false;
      notifyListeners();
    }
  }

  void clear() {
    _query = '';
    _results = const <SearchResult>[];
    _error = null;
    _aiAnswer = null;
    notifyListeners();
  }
}
