import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/errors/app_exception.dart';

/// Wraps the `record` plugin: microphone permission, start/pause/resume/stop,
/// elapsed time and a live amplitude value for the waveform.
class RecordingController extends ChangeNotifier {
  final AudioRecorder _recorder = AudioRecorder();
  final Stopwatch _stopwatch = Stopwatch();

  Timer? _timer;
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  StreamSubscription<RecordState>? _stateSubscription;

  bool _isRecording = false;
  bool _isPaused = false;
  bool _starting = false;
  Duration _elapsed = Duration.zero;
  double _amplitude = 0;
  String? _filePath;
  String? _error;
  bool _permissionDenied = false;

  bool get isRecording => _isRecording;
  bool get isPaused => _isPaused;
  bool get starting => _starting;
  Duration get elapsed => _elapsed;
  double get amplitude => _amplitude;
  String? get filePath => _filePath;
  String? get error => _error;
  bool get permissionDenied => _permissionDenied;

  Future<bool> start() async {
    if (_isRecording || _starting) return false;
    _starting = true;
    _error = null;
    _permissionDenied = false;
    notifyListeners();

    try {
      final bool allowed = await _recorder.hasPermission();
      if (!allowed) {
        _permissionDenied = true;
        _error =
            'Microphone access is required to record the meeting. '
            'Allow the Microphone permission in Android settings and try again.';
        return false;
      }

      final Directory dir = await getTemporaryDirectory();
      final String path =
          '${dir.path}/meeting_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 96000,
          sampleRate: 44100,
          numChannels: 1,
        ),
        path: path,
      );

      _filePath = path;
      _isRecording = true;
      _isPaused = false;
      _elapsed = Duration.zero;
      _stopwatch
        ..reset()
        ..start();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        _elapsed = _stopwatch.elapsed;
        notifyListeners();
      });
      _amplitudeSubscription = _recorder
          .onAmplitudeChanged(const Duration(milliseconds: 220))
          .listen((Amplitude amp) {
            // Amplitude is reported in dBFS (roughly -60..0).
            _amplitude = ((amp.current + 50) / 50).clamp(0.0, 1.0);
            notifyListeners();
          });
      _stateSubscription = _recorder.onStateChanged().listen((
        RecordState state,
      ) {
        if (state == RecordState.pause) {
          _isPaused = true;
          _stopwatch.stop();
          notifyListeners();
        }
      });
      return true;
    } catch (error) {
      _error = describeError(error);
      _isRecording = false;
      return false;
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  Future<void> pause() async {
    if (!_isRecording || _isPaused) return;
    try {
      await _recorder.pause();
      _stopwatch.stop();
      _isPaused = true;
      _amplitude = 0;
    } catch (error) {
      _error = describeError(error);
    }
    notifyListeners();
  }

  Future<void> resume() async {
    if (!_isRecording || !_isPaused) return;
    try {
      await _recorder.resume();
      _stopwatch.start();
      _isPaused = false;
    } catch (error) {
      _error = describeError(error);
    }
    notifyListeners();
  }

  /// Stops the recorder and returns the audio file path.
  Future<String?> stop() async {
    if (!_isRecording) return _filePath;
    try {
      final String? path = await _recorder.stop();
      _stopwatch.stop();
      _elapsed = _stopwatch.elapsed;
      return path ?? _filePath;
    } catch (error) {
      _error = describeError(error);
      return _filePath;
    } finally {
      await _cleanUp();
    }
  }

  Future<void> cancel() async {
    try {
      if (_isRecording) await _recorder.cancel();
    } catch (_) {
      // Ignore: cancelling is already a discard path.
    }
    final String? path = _filePath;
    await _cleanUp();
    if (path != null) {
      final File file = File(path);
      if (file.existsSync()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _cleanUp() async {
    _timer?.cancel();
    _timer = null;
    await _amplitudeSubscription?.cancel();
    _amplitudeSubscription = null;
    await _stateSubscription?.cancel();
    _stateSubscription = null;
    _isRecording = false;
    _isPaused = false;
    _amplitude = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _amplitudeSubscription?.cancel();
    _stateSubscription?.cancel();
    _recorder.dispose();
    super.dispose();
  }
}
