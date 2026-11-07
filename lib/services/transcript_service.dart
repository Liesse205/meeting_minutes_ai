import '../models/group.dart';
import '../models/meeting.dart';
import '../models/transcript.dart';
import 'data/app_data_store.dart';
import 'data/collections.dart';
import 'data/store_query.dart';

/// Persists transcripts. The transcript document id is the meeting id.
class TranscriptService {
  TranscriptService(this._store);

  final AppDataStore _store;

  Stream<Transcript?> watch(String meetingId) {
    return _store
        .watchDocument(Db.transcript(meetingId))
        .map(
          (Map<String, dynamic>? data) =>
              data == null ? null : Transcript.fromMap(meetingId, data),
        );
  }

  Future<Transcript?> get(String meetingId) async {
    final Map<String, dynamic>? data = await _store.getDocument(
      Db.transcript(meetingId),
    );
    return data == null ? null : Transcript.fromMap(meetingId, data);
  }

  Future<void> save({
    required Meeting meeting,
    required Group group,
    required String text,
    required TranscriptSource source,
    int durationSeconds = 0,
    String? audioStoragePath,
    String? audioUrl,
    String? model,
  }) async {
    final DateTime now = DateTime.now();
    final Transcript transcript = Transcript(
      meetingId: meeting.id,
      groupId: group.id,
      text: text.trim(),
      createdAt: now,
      updatedAt: now,
      source: source,
      durationSeconds: durationSeconds,
      audioStoragePath: audioStoragePath,
      audioUrl: audioUrl,
      aiModel: model,
      memberIds: group.memberIds,
    );
    await _store.setDocument(Db.transcript(meeting.id), transcript.toMap());
  }

  Future<void> markFailed(
    String meetingId,
    String groupId,
    String message, {
    List<String> memberIds = const <String>[],
  }) async {
    final DateTime now = DateTime.now();
    await _store.setDocument(
      Db.transcript(meetingId),
      Transcript(
        meetingId: meetingId,
        groupId: groupId,
        text: '',
        createdAt: now,
        updatedAt: now,
        status: ProcessingStatus.failed,
        error: message,
        memberIds: memberIds,
      ).toMap(),
    );
  }

  Future<void> delete(String meetingId) =>
      _store.deleteDocument(Db.transcript(meetingId));

  /// All transcripts the user can access — used by meeting search.
  Future<List<Transcript>> getAccessible(String uid, {int limit = 60}) async {
    final List<StoreDocument> docs = await _store.getQuery(
      StoreQuery(Db.transcripts)
          .where('memberIds', StoreFilterOp.arrayContains, uid)
          .take(limit),
    );
    return docs
        .map((StoreDocument d) => Transcript.fromMap(d.id, d.data))
        .toList();
  }
}
