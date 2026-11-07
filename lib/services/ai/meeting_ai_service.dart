import 'dart:io';

import '../../models/meeting.dart';
import '../../models/meeting_analysis.dart';

/// A natural-language search answer produced by Gemini.
class AiSearchAnswer {
  const AiSearchAnswer({required this.answer, required this.meetingIds});

  final String answer;
  final List<String> meetingIds;
}

/// Boundary between the app and the AI provider.
///
/// In production every call goes through a Firebase Cloud Function so the Gemini
/// API key never reaches the device. The sandbox implementation performs local,
/// rule-based analysis instead and explicitly reports that transcription is
/// unavailable without a configured backend.
abstract class MeetingAiService {
  /// False when the provider cannot process requests (no credentials).
  bool get isAvailable;

  /// True when transcription of recorded audio is possible.
  bool get canTranscribe;

  /// Short label shown in the UI, e.g. "Gemini 2.5 Flash".
  String get providerLabel;

  String? get unavailabilityReason;

  /// Returns the transcript text for a stored recording.
  Future<String> transcribeAudio({
    required String meetingId,
    required String storagePath,
    File? localFile,
    void Function(String stage)? onStage,
  });

  Future<MeetingAnalysis> analyzeTranscript({
    required String transcript,
    required List<MeetingParticipant> participants,
    required DateTime meetingDate,
    String? meetingTitle,
  });

  /// Optional Gemini-assisted natural-language search. Returns `null` when the
  /// provider does not support it.
  Future<AiSearchAnswer?> semanticSearch({
    required String query,
    required String context,
  });
}
