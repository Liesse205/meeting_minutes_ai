import 'package:cloud_firestore/cloud_firestore.dart';

import 'app_data_store.dart';
import 'store_query.dart';

/// Firestore implementation of [AppDataStore].
///
/// All timestamps are normalised to [DateTime] on read and every Dart [DateTime]
/// is written as a Firestore `Timestamp`, so models stay free of Firestore types.
class FirestoreDataStore implements AppDataStore {
  FirestoreDataStore({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  bool get isLocal => false;

  // ------------------------------------------------------------------- reads

  @override
  Stream<Map<String, dynamic>?> watchDocument(String path) {
    return _docRef(path)
        .snapshots()
        .map((DocumentSnapshot<Map<String, dynamic>> snapshot) {
          final Map<String, dynamic>? data = snapshot.data();
          if (!snapshot.exists || data == null) return null;
          final Map<String, dynamic> normalized = _normalizeMap(data);
          normalized['id'] = snapshot.id;
          return normalized;
        });
  }

  @override
  Future<Map<String, dynamic>?> getDocument(String path) async {
    final DocumentSnapshot<Map<String, dynamic>> snapshot = await _docRef(path)
        .get();
    final Map<String, dynamic>? data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    final Map<String, dynamic> normalized = _normalizeMap(data);
    normalized['id'] = snapshot.id;
    return normalized;
  }

  @override
  Stream<List<StoreDocument>> watchQuery(StoreQuery query) {
    if (query.isImpossible) {
      return Stream<List<StoreDocument>>.value(const <StoreDocument>[]);
    }
    return _applyQuery(query).snapshots().map(_mapSnapshot);
  }

  @override
  Future<List<StoreDocument>> getQuery(StoreQuery query) async {
    if (query.isImpossible) return const <StoreDocument>[];
    final QuerySnapshot<Map<String, dynamic>> snapshot = await _applyQuery(
      query,
    ).get();
    return _mapSnapshot(snapshot);
  }

  // ------------------------------------------------------------------ writes

  @override
  Future<void> setDocument(
    String path,
    Map<String, dynamic> data, {
    bool merge = false,
  }) {
    return _docRef(path).set(_prepare(data), SetOptions(merge: merge));
  }

  @override
  Future<void> updateDocument(String path, Map<String, dynamic> data) {
    return _docRef(path).update(_prepare(data));
  }

  @override
  Future<void> deleteDocument(String path) => _docRef(path).delete();

  @override
  Future<void> writeBatch(List<StoreWrite> writes) async {
    if (writes.isEmpty) return;
    final WriteBatch batch = _db.batch();
    for (final StoreWrite write in writes) {
      final DocumentReference<Map<String, dynamic>> ref = _docRef(write.path);
      switch (write.type) {
        case StoreWriteType.set:
          batch.set(ref, _prepare(write.data), SetOptions(merge: write.merge));
        case StoreWriteType.update:
          batch.update(ref, _prepare(write.data));
        case StoreWriteType.delete:
          batch.delete(ref);
      }
    }
    await batch.commit();
  }

  // ---------------------------------------------------------------- internals

  List<StoreDocument> _mapSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    return snapshot.docs.map((QueryDocumentSnapshot<Map<String, dynamic>> doc) {
      final Map<String, dynamic> data = _normalizeMap(doc.data());
      data['id'] = doc.id;
      return StoreDocument(doc.id, data);
    }).toList();
  }

  Query<Map<String, dynamic>> _applyQuery(StoreQuery query) {
    Query<Map<String, dynamic>> ref = _collectionRef(query.collectionPath);
    for (final StoreFilter filter in query.filters) {
      ref = _applyFilter(ref, filter);
    }
    if (query.orderBy != null) {
      ref = ref.orderBy(
        query.orderBy!.field,
        descending: query.orderBy!.descending,
      );
    }
    if (query.limit != null) ref = ref.limit(query.limit!);
    return ref;
  }

  Query<Map<String, dynamic>> _applyFilter(
    Query<Map<String, dynamic>> ref,
    StoreFilter filter,
  ) {
    switch (filter.op) {
      case StoreFilterOp.isEqualTo:
        return ref.where(filter.field, isEqualTo: filter.value);
      case StoreFilterOp.isNotEqualTo:
        return ref.where(filter.field, isNotEqualTo: filter.value);
      case StoreFilterOp.isGreaterThan:
        return ref.where(filter.field, isGreaterThan: filter.value);
      case StoreFilterOp.isGreaterThanOrEqualTo:
        return ref.where(filter.field, isGreaterThanOrEqualTo: filter.value);
      case StoreFilterOp.isLessThan:
        return ref.where(filter.field, isLessThan: filter.value);
      case StoreFilterOp.isLessThanOrEqualTo:
        return ref.where(filter.field, isLessThanOrEqualTo: filter.value);
      case StoreFilterOp.arrayContains:
        return ref.where(filter.field, arrayContains: filter.value);
      case StoreFilterOp.arrayContainsAny:
        return ref.where(
          filter.field,
          arrayContainsAny: (filter.value! as List).cast<Object?>(),
        );
      case StoreFilterOp.whereIn:
        return ref.where(
          filter.field,
          whereIn: (filter.value! as List).cast<Object?>(),
        );
    }
  }

  DocumentReference<Map<String, dynamic>> _docRef(String path) {
    final List<String> parts = _segments(path);
    if (parts.length.isOdd) {
      throw ArgumentError(
        'Document path needs an even number of segments: $path',
      );
    }
    CollectionReference<Map<String, dynamic>> collection = _db.collection(
      parts.first,
    );
    for (int i = 1; i < parts.length; i += 2) {
      final DocumentReference<Map<String, dynamic>> doc = collection.doc(
        parts[i],
      );
      if (i + 1 < parts.length) {
        collection = doc.collection(parts[i + 1]);
      } else {
        return doc;
      }
    }
    throw ArgumentError('Invalid document path: $path');
  }

  CollectionReference<Map<String, dynamic>> _collectionRef(String path) {
    final List<String> parts = _segments(path);
    if (parts.length.isEven) {
      throw ArgumentError(
        'Collection path needs an odd number of segments: $path',
      );
    }
    CollectionReference<Map<String, dynamic>> collection = _db.collection(
      parts.first,
    );
    for (int i = 1; i + 1 < parts.length; i += 2) {
      collection = collection.doc(parts[i]).collection(parts[i + 1]);
    }
    return collection;
  }

  List<String> _segments(String path) =>
      path.split('/').where((String part) => part.trim().isNotEmpty).toList();

  Map<String, dynamic> _prepare(Map<String, dynamic> data) {
    return data.map(
      (String key, Object? value) =>
          MapEntry<String, dynamic>(key, _encodeValue(value)),
    );
  }

  Object? _encodeValue(Object? value) {
    if (value == null) return null;
    if (identical(value, serverTimestamp)) return FieldValue.serverTimestamp();
    if (value is DateTime) return Timestamp.fromDate(value);
    if (value is Map) {
      return value.map(
        (Object? key, Object? v) =>
            MapEntry<String, Object?>(key.toString(), _encodeValue(v)),
      );
    }
    if (value is List) return value.map(_encodeValue).toList();
    return value;
  }

  Map<String, dynamic> _normalizeMap(Map<String, dynamic> data) {
    return data.map(
      (String key, Object? value) =>
          MapEntry<String, dynamic>(key, _normalizeValue(value)),
    );
  }

  Object? _normalizeValue(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is Map) {
      return value.map(
        (Object? key, Object? v) =>
            MapEntry<String, Object?>(key.toString(), _normalizeValue(v)),
      );
    }
    if (value is List) return value.map(_normalizeValue).toList();
    return value;
  }
}
