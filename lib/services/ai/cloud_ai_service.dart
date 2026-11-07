import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';

import '../../core/config/app_config.dart';
import '../../core/errors/app_exception.dart';
import '../../models/meeting.dart';
import '../../models/meeting_analysis.dart';
import 'meeting_ai_service.dart';

/// Calls the Cloud Functions that host Gemini.
///
/// Expected functions (see `functions/index.js`):
///  * `transcribeMeetingAudio({meetingId, storagePath})` -> `{transcript}`
///  * `analyzeMeetingMinutes({transcript, participants, meetingDate, title})`
///  * `searchMeetings({query, context})` -> `{answer, meetingIds}`
class CloudAiService implements MeetingAiService {
  CloudAiService({FirebaseFunctions? functions})
    : _functions =
          functions ??
          FirebaseFunctions.instanceFor(region: AppConfig.functionsRegion);

  final FirebaseFunctions _functions;

  @override
  bool get isAvailable => true;

  @override
  bool get canTranscribe => true;

  @override
  String get providerLabel => 'Google Gemini (Cloud Functions)';

  @override
  String? get unavailabilityReason => null;

  @override
  Future<String> transcribeAudio({
    required String meetingId,
    required String storagePath,
    File? localFile,
    void Function(String stage)? onStage,
  }) async {
    onStage?.call('Uploading transcription request');
    try {
      final HttpsCallableResult<dynamic> result =
          await _callable('transcribeMeetingAudio').call(<String, dynamic>{
            'meetingId': meetingId,
            'storagePath': storagePath,
          });
      final Object? data = result.data;
      if (data is Map) {
        final String transcript = (data['transcript'] ?? '').toString().trim();
        if (transcript.isEmpty) {
          throw const AppException(
            'The transcription service returned no speech. Make sure the meeting was audible.',
          );
        }
        return transcript;
      }
      throw const AppException(
        'Unexpected response from the transcription service.',
      );
    } catch (error) {
      throw _mapError(error, action: 'transcribe this recording');
    }
  }

  @override
  Future<MeetingAnalysis> analyzeTranscript({
    required String transcript,
    required List<MeetingParticipant> participants,
    required DateTime meetingDate,
    String? meetingTitle,
  }) async {
    final String trimmed =
        transcript.length > AppConfig.maxTranscriptCharactersForAnalysis
        ? transcript.substring(0, AppConfig.maxTranscriptCharactersForAnalysis)
        : transcript;
    try {
      final HttpsCallableResult<dynamic> result =
          await _callable('analyzeMeetingMinutes').call(<String, dynamic>{
            'transcript': trimmed,
            'participants': participants
                .map(
                  (MeetingParticipant p) => <String, dynamic>{
                    'name': p.name,
                    'userId': p.userId,
                  },
                )
                .toList(),
            'meetingDate': meetingDate.toIso8601String(),
            'title': meetingTitle ?? '',
          });
      final Object? data = result.data;
      final Map<String, dynamic> json = data is Map
          ? data.map(
              (Object? key, Object? value) => MapEntry(key.toString(), value),
            )
          : <String, dynamic>{};
      final MeetingAnalysis analysis = MeetingAnalysis.fromAiJson(
        json,
        participants: participants,
        meetingDate: meetingDate,
        model: json['model']?.toString() ?? 'gemini',
      );
      if (analysis.isEmpty) {
        throw const AppException(
          'Gemini could not find any meeting content in this transcript.',
        );
      }
      return analysis;
    } catch (error) {
      throw _mapError(error, action: 'analyse this meeting');
    }
  }

  @override
  Future<AiSearchAnswer?> semanticSearch({
    required String query,
    required String context,
  }) async {
    try {
      final HttpsCallableResult<dynamic> result = await _callable(
        'searchMeetings',
      ).call(<String, dynamic>{'query': query, 'context': context});
      final Object? data = result.data;
      if (data is Map) {
        final String answer = (data['answer'] ?? '').toString().trim();
        final List<String> ids = (data['meetingIds'] is List)
            ? (data['meetingIds'] as List)
                  .map((Object? e) => e.toString())
                  .toList()
            : <String>[];
        if (answer.isEmpty) return null;
        return AiSearchAnswer(answer: answer, meetingIds: ids);
      }
      return null;
    } catch (_) {
      // Search must keep working with keyword results even if AI is unavailable.
      return null;
    }
  }

  HttpsCallable _callable(String name) => _functions.httpsCallable(
    name,
    options: HttpsCallableOptions(timeout: const Duration(minutes: 9)),
  );

  AppException _mapError(Object error, {required String action}) {
    if (error is AppException) return error;
    if (error is FirebaseFunctionsException) {
      final String message = error.message ?? '';
      if (message.contains('GEMINI_API_KEY') ||
          error.code == 'failed-precondition') {
        return const FeatureUnavailableException(
          'The AI backend has no Gemini API key configured. Add GEMINI_API_KEY to the '
          'Cloud Functions environment and redeploy (see README -> AI setup).',
          code: 'ai-not-configured',
        );
      }
      switch (error.code) {
        case 'unauthenticated':
          return const AppException('Please sign in again to use AI features.');
        case 'permission-denied':
          return const PermissionDeniedException(
            'You do not have access to this meeting.',
          );
        case 'not-found':
          return const NotFoundException(
            'The recording could not be found for transcription.',
          );
        case 'deadline-exceeded':
          return AppException(
            'The AI request timed out while trying to $action. Try a shorter recording.',
            code: 'timeout',
          );
        case 'resource-exhausted':
          return const AppException(
            'The AI service is busy or the quota is exhausted. Try again later.',
          );
        case 'unavailable':
          return const AppException(
            'Cannot reach the AI service. Check your connection and retry.',
          );
        default:
          return AppException(
            'Could not $action: ${message.isEmpty ? error.code : message}',
            code: error.code,
          );
      }
    }
    return AppException('Could not $action. Please try again.', cause: error);
  }
}
