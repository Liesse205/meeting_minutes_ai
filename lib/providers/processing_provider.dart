import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../models/group.dart';
import '../models/meeting.dart';
import '../models/meeting_analysis.dart';
import '../models/transcript.dart';
import '../services/app_services.dart';

/// Drives the transcription + AI analysis pipeline shown on the processing
/// screen, and keeps its progress so the UI can display real stages.
class ProcessingProvider extends ChangeNotifier {
  ProcessingProvider(this._services);

  final AppServices _services;

  String? _meetingId;
  double _progress = 0;
  String _stage = '';
  bool _running = false;
  String? _error;
  MeetingAnalysis? _analysis;
  bool _transcriptionUnavailable = false;
  bool _done = false;

  String? get meetingId => _meetingId;
  double get progress => _progress;
  String get stage => _stage;
  bool get running => _running;
  String? get error => _error;
  MeetingAnalysis? get analysis => _analysis;
  bool get transcriptionUnavailable => _transcriptionUnavailable;
  bool get done => _done;
  bool get canTranscribe => _services.ai.canTranscribe;
  String get providerLabel => _services.ai.providerLabel;

  void reset() {
    _meetingId = null;
    _progress = 0;
    _stage = '';
    _running = false;
    _error = null;
    _analysis = null;
    _transcriptionUnavailable = false;
    _done = false;
    notifyListeners();
  }

  /// Upload → transcribe → analyse. Used right after a recording stops.
  Future<bool> processRecording({
    required Meeting meeting,
    required Group group,
    required String localFilePath,
    required int durationSeconds,
  }) async {
    _begin(meeting.id, 'Uploading the recording');
    try {
      String? storagePath = meeting.audioStoragePath;
      String? audioUrl = meeting.audioUrl;
      final File file = File(localFilePath);

      if (file.existsSync()) {
        final stored = await _services.audioStorage.upload(
          file: file,
          groupId: group.id,
          meetingId: meeting.id,
        );
        storagePath = stored.storagePath;
        audioUrl = stored.downloadUrl;
      }

      await _services.meetings.saveRecording(
        meeting,
        durationSeconds: durationSeconds,
        storagePath: storagePath,
        audioUrl: audioUrl,
      );
      final Meeting withAudio = meeting.copyWith(
        durationSeconds: durationSeconds,
        audioStoragePath: storagePath,
        audioUrl: audioUrl,
      );

      _update(0.3, 'Converting speech to text');
      final String text = await _services.ai.transcribeAudio(
        meetingId: meeting.id,
        storagePath: storagePath ?? '',
        localFile: file.existsSync() ? file : null,
        onStage: (String stage) => _update(0.4, stage),
      );

      _update(0.55, 'Saving the transcript');
      await _services.transcripts.save(
        meeting: withAudio,
        group: group,
        text: text,
        source: TranscriptSource.recorded,
        durationSeconds: durationSeconds,
        audioStoragePath: storagePath,
        audioUrl: audioUrl,
        model: _services.ai.providerLabel,
      );
      await _services.meetings.markStage(
        withAudio,
        transcript: ProcessingStatus.ready,
        analysis: ProcessingStatus.processing,
      );

      return await _analyse(meeting: withAudio, group: group, transcript: text);
    } catch (error) {
      await _fail(meeting, group, error);
      return false;
    }
  }

  /// Saves a pasted/typed transcript and analyses it (used when audio
  /// transcription is unavailable, or to correct a bad transcript).
  Future<bool> analyseTranscriptText({
    required Meeting meeting,
    required Group group,
    required String text,
    TranscriptSource source = TranscriptSource.imported,
  }) async {
    _begin(meeting.id, 'Saving the transcript');
    try {
      if (text.trim().length < 40) {
        throw const AppException(
          'The transcript is too short to analyse (minimum 40 characters).',
        );
      }
      await _services.transcripts.save(
        meeting: meeting,
        group: group,
        text: text,
        source: source,
        durationSeconds: meeting.durationSeconds,
        audioStoragePath: meeting.audioStoragePath,
        audioUrl: meeting.audioUrl,
        model: _services.ai.providerLabel,
      );
      await _services.meetings.markStage(
        meeting,
        transcript: ProcessingStatus.ready,
        analysis: ProcessingStatus.processing,
      );
      _update(0.4, 'Reading the transcript');
      return await _analyse(meeting: meeting, group: group, transcript: text);
    } catch (error) {
      await _fail(meeting, group, error);
      return false;
    }
  }

  /// Re-runs analysis on an existing transcript (after a failure or retry).
  Future<bool> retryAnalysis({
    required Meeting meeting,
    required Group group,
  }) async {
    _begin(meeting.id, 'Loading the transcript');
    try {
      final Transcript? transcript = await _services.transcripts.get(
        meeting.id,
      );
      if (transcript == null || transcript.isEmpty) {
        throw const AppException('There is no transcript to analyse yet.');
      }
      return await _analyse(
        meeting: meeting,
        group: group,
        transcript: transcript.text,
      );
    } catch (error) {
      await _fail(meeting, group, error);
      return false;
    }
  }

  Future<bool> retryTranscription({
    required Meeting meeting,
    required Group group,
    required String localFilePath,
    required int durationSeconds,
  }) {
    return processRecording(
      meeting: meeting,
      group: group,
      localFilePath: localFilePath,
      durationSeconds: durationSeconds,
    );
  }

  Future<bool> _analyse({
    required Meeting meeting,
    required Group group,
    required String transcript,
  }) async {
    _update(0.7, 'Finding decisions, owners and deadlines');
    final MeetingAnalysis result = await _services.ai.analyzeTranscript(
      transcript: transcript,
      participants: meeting.participants,
      meetingDate: meeting.scheduledAt,
      meetingTitle: meeting.title,
    );
    _update(0.92, 'Saving the AI draft for review');
    await _services.meetings.saveAnalysisDraft(
      meeting,
      result,
      memberIds: group.memberIds,
    );
    _analysis = result;
    _running = false;
    _done = true;
    _error = null;
    _progress = 1;
    _stage = 'Minutes ready for review';
    notifyListeners();
    return true;
  }

  Future<void> _fail(Meeting meeting, Group group, Object error) async {
    final String message = describeError(error);
    _running = false;
    _done = false;
    _error = message;
    _stage = 'Processing failed';
    _transcriptionUnavailable =
        error is FeatureUnavailableException &&
        (error.code == 'transcription-unavailable' ||
            error.code == 'ai-not-configured');
    try {
      await _services.meetings.markStage(
        meeting,
        transcript: ProcessingStatus.failed,
      );
      await _services.meetings.markProcessingFailed(meeting, message);
      final Transcript? existing = await _services.transcripts.get(meeting.id);
      if (existing == null) {
        await _services.transcripts.markFailed(
          meeting.id,
          group.id,
          message,
          memberIds: group.memberIds,
        );
      }
    } catch (_) {
      // The UI already shows the original error; status updates are best effort.
    }
    notifyListeners();
  }

  void _begin(String meetingId, String stage) {
    _meetingId = meetingId;
    _running = true;
    _done = false;
    _error = null;
    _analysis = null;
    _transcriptionUnavailable = false;
    _progress = 0.08;
    _stage = stage;
    notifyListeners();
  }

  void _update(double progress, String stage) {
    _progress = progress.clamp(0.0, 1.0);
    _stage = stage;
    notifyListeners();
  }
}
