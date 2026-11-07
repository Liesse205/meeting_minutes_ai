import 'store_query.dart';

/// The single persistence contract used by every service.
///
/// Two implementations exist:
///  * [FirestoreDataStore] – the production backend (Firebase).
///  * [MemoryDataStore] – a local sandbox used when Firebase credentials are
///    absent, so the application stays runnable and testable.
abstract class AppDataStore {
  /// True for the local sandbox (used only for UI hints / demo banner).
  bool get isLocal;

  Stream<Map<String, dynamic>?> watchDocument(String path);

  Future<Map<String, dynamic>?> getDocument(String path);

  Future<void> setDocument(
    String path,
    Map<String, dynamic> data, {
    bool merge = false,
  });

  Future<void> updateDocument(String path, Map<String, dynamic> data);

  Future<void> deleteDocument(String path);

  Stream<List<StoreDocument>> watchQuery(StoreQuery query);

  Future<List<StoreDocument>> getQuery(StoreQuery query);

  Future<void> writeBatch(List<StoreWrite> writes);
}
