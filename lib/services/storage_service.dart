import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../core/utils/app_log.dart';

/// The result of persisting a recording.
class StoredAudio {
  const StoredAudio({
    required this.storagePath,
    this.downloadUrl,
    this.localPath,
  });

  final String storagePath;

  /// Public/authenticated download URL (Firebase only).
  final String? downloadUrl;

  /// Device path (sandbox only).
  final String? localPath;

  bool get isLocal => localPath != null;
}

abstract class AudioStorageService {
  bool get isLocal;

  Future<StoredAudio> upload({
    required File file,
    required String groupId,
    required String meetingId,
  });

  Future<void> delete(StoredAudio audio);
}

/// Uploads meeting audio to Firebase Storage under
/// `meetings/{groupId}/{meetingId}/audio.m4a`.
class FirebaseAudioStorage implements AudioStorageService {
  FirebaseAudioStorage({FirebaseStorage? storage})
    : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  @override
  bool get isLocal => false;

  @override
  Future<StoredAudio> upload({
    required File file,
    required String groupId,
    required String meetingId,
  }) async {
    final String path = 'meetings/$groupId/$meetingId/audio.m4a';
    final Reference ref = _storage.ref(path);
    await ref.putFile(
      file,
      SettableMetadata(
        contentType: 'audio/mp4',
        cacheControl: 'private, max-age=3600',
      ),
    );
    final String url = await ref.getDownloadURL();
    return StoredAudio(storagePath: path, downloadUrl: url);
  }

  @override
  Future<void> delete(StoredAudio audio) async {
    try {
      await _storage.ref(audio.storagePath).delete();
    } catch (error) {
      AppLog.e('Could not delete audio from Storage', error);
    }
  }
}

/// Keeps the recording on the device (sandbox mode).
class LocalAudioStorage implements AudioStorageService {
  @override
  bool get isLocal => true;

  @override
  Future<StoredAudio> upload({
    required File file,
    required String groupId,
    required String meetingId,
  }) async {
    final Directory dir = await getApplicationDocumentsDirectory();
    final Directory target = Directory('${dir.path}/recordings/$groupId');
    if (!target.existsSync()) target.createSync(recursive: true);
    final File copy = await file.copy('${target.path}/$meetingId.m4a');
    return StoredAudio(storagePath: copy.path, localPath: copy.path);
  }

  @override
  Future<void> delete(StoredAudio audio) async {
    final String path = audio.localPath ?? audio.storagePath;
    if (path.isEmpty) return;
    final File file = File(path);
    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (error) {
        AppLog.e('Could not delete local audio', error);
      }
    }
  }
}
