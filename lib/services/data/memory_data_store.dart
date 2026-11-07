import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/utils/app_log.dart';
import 'app_data_store.dart';
import 'store_query.dart';

/// A local, persistent sandbox backend.
///
/// It implements the exact same API as [FirestoreDataStore] (documents,
/// queries, filters, ordering, batches) and stores everything in
/// `SharedPreferences`, so the application can be explored end-to-end before
/// Firebase credentials exist. It is **not** a production database: it lives on
/// one device and is never used when Firebase is configured.
class MemoryDataStore implements AppDataStore {
  MemoryDataStore();

  static const String _storageKey = 'mmai.sandbox.v1';

  final Map<String, Map<String, dynamic>> _documents =
      <String, Map<String, dynamic>>{};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  SharedPreferences? _prefs;
  Timer? _saveTimer;
  bool _loaded = false;

  bool get isLoaded => _loaded;

  @override
  bool get isLocal => true;

  // -------------------------------------------------------------- lifecycle

  Future<void> load() async {
    if (_loaded) return;
    try {
      _prefs = await SharedPreferences.getInstance();
      final String? raw = _prefs?.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final Object? decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((Object? path, Object? value) {
            if (value is Map) {
              _documents[path.toString()] = _decodeMap(value);
            }
          });
        }
      }
    } catch (error) {
      AppLog.e('Could not load sandbox data', error);
    }
    _loaded = true;
  }

  Future<void> clear() async {
    _documents.clear();
    _notify();
    _saveTimer?.cancel();
    await _prefs?.remove(_storageKey);
  }

  void dispose() {
    _saveTimer?.cancel();
    _changes.close();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), _flush);
  }

  Future<void> _flush() async {
    final SharedPreferences? prefs = _prefs;
    if (prefs == null) return;
    try {
      final Map<String, dynamic> encoded = _documents.map(
        (String path, Map<String, dynamic> data) =>
            MapEntry<String, dynamic>(path, _encodeMap(data)),
      );
      await prefs.setString(_storageKey, jsonEncode(encoded));
    } catch (error) {
      AppLog.e('Could not persist sandbox data', error);
    }
  }

  void _notify() {
    if (_changes.isClosed) return;
    _changes.add(null);
    _scheduleSave();
  }

  // ------------------------------------------------------------------- reads

  @override
  Stream<Map<String, dynamic>?> watchDocument(String path) {
    Stream<Map<String, dynamic>?> build() async* {
      yield _clone(_documents[path]);
      await for (final _ in _changes.stream) {
        yield _clone(_documents[path]);
      }
    }

    return build();
  }

  @override
  Future<Map<String, dynamic>?> getDocument(String path) async =>
      _clone(_documents[path]);

  @override
  Stream<List<StoreDocument>> watchQuery(StoreQuery query) {
    if (query.isImpossible) {
      return Stream<List<StoreDocument>>.value(const <StoreDocument>[]);
    }
    Stream<List<StoreDocument>> build() async* {
      yield _runQuery(query);
      await for (final _ in _changes.stream) {
        yield _runQuery(query);
      }
    }

    return build();
  }

  @override
  Future<List<StoreDocument>> getQuery(StoreQuery query) async {
    if (query.isImpossible) return const <StoreDocument>[];
    return _runQuery(query);
  }

  // ------------------------------------------------------------------ writes

  @override
  Future<void> setDocument(
    String path,
    Map<String, dynamic> data, {
    bool merge = false,
  }) async {
    final Map<String, dynamic> prepared = _prepareMap(data);
    if (merge && _documents.containsKey(path)) {
      _documents[path] = <String, dynamic>{..._documents[path]!, ...prepared};
    } else {
      _documents[path] = prepared;
    }
    _notify();
  }

  @override
  Future<void> updateDocument(String path, Map<String, dynamic> data) async {
    final Map<String, dynamic>? existing = _documents[path];
    if (existing == null) {
      throw StateError('Document does not exist: $path');
    }
    _documents[path] = <String, dynamic>{...existing, ..._prepareMap(data)};
    _notify();
  }

  @override
  Future<void> deleteDocument(String path) async {
    _documents.remove(path);
    _notify();
  }

  @override
  Future<void> writeBatch(List<StoreWrite> writes) async {
    for (final StoreWrite write in writes) {
      switch (write.type) {
        case StoreWriteType.set:
          await setDocument(write.path, write.data, merge: write.merge);
        case StoreWriteType.update:
          await updateDocument(write.path, write.data);
        case StoreWriteType.delete:
          _documents.remove(write.path);
      }
    }
    _notify();
  }

  // ---------------------------------------------------------------- internals

  List<StoreDocument> _runQuery(StoreQuery query) {
    final String prefix = '${query.collectionPath}/';
    final List<StoreDocument> results = <StoreDocument>[];

    for (final MapEntry<String, Map<String, dynamic>> entry
        in _documents.entries) {
      if (!entry.key.startsWith(prefix)) continue;
      final String remainder = entry.key.substring(prefix.length);
      // Direct children of this collection only (no nested documents).
      if (remainder.contains('/')) continue;
      if (!_matches(entry.value, query.filters)) continue;
      results.add(StoreDocument(remainder, _clone(entry.value)!));
    }

    final StoreOrder? order = query.orderBy;
    if (order != null) {
      results.sort((StoreDocument a, StoreDocument b) {
        final int comparison = _compareValues(
          a.data[order.field],
          b.data[order.field],
        );
        return order.descending ? -comparison : comparison;
      });
    }
    if (query.limit != null && results.length > query.limit!) {
      return results.sublist(0, query.limit!);
    }
    return results;
  }

  bool _matches(Map<String, dynamic> data, List<StoreFilter> filters) {
    for (final StoreFilter filter in filters) {
      final Object? value = data[filter.field];
      switch (filter.op) {
        case StoreFilterOp.isEqualTo:
          if (!_equals(value, filter.value)) return false;
        case StoreFilterOp.isNotEqualTo:
          if (_equals(value, filter.value)) return false;
        case StoreFilterOp.isGreaterThan:
          if (_compareValues(value, filter.value) <= 0) return false;
        case StoreFilterOp.isGreaterThanOrEqualTo:
          if (_compareValues(value, filter.value) < 0) return false;
        case StoreFilterOp.isLessThan:
          if (_compareValues(value, filter.value) >= 0) return false;
        case StoreFilterOp.isLessThanOrEqualTo:
          if (_compareValues(value, filter.value) > 0) return false;
        case StoreFilterOp.arrayContains:
          if (value is! List ||
              !value.any((Object? item) => _equals(item, filter.value))) {
            return false;
          }
        case StoreFilterOp.arrayContainsAny:
          final List<Object?> wanted = (filter.value! as List).cast<Object?>();
          if (value is! List) return false;
          if (!value.any(
            (Object? item) => wanted.any((Object? w) => _equals(item, w)),
          )) {
            return false;
          }
        case StoreFilterOp.whereIn:
          final List<Object?> wanted = (filter.value! as List).cast<Object?>();
          if (!wanted.any((Object? w) => _equals(value, w))) return false;
      }
    }
    return true;
  }

  bool _equals(Object? a, Object? b) {
    if (a is DateTime && b is DateTime) return a.isAtSameMomentAs(b);
    return a == b;
  }

  int _compareValues(Object? a, Object? b) {
    if (a == null && b == null) return 0;
    if (a == null) return -1;
    if (b == null) return 1;
    if (a is DateTime && b is DateTime) return a.compareTo(b);
    if (a is num && b is num) return a.compareTo(b);
    if (a is String && b is String) return a.compareTo(b);
    if (a is bool && b is bool) return (a ? 1 : 0).compareTo(b ? 1 : 0);
    return a.toString().compareTo(b.toString());
  }

  Map<String, dynamic> _prepareMap(Map<String, dynamic> data) {
    return data.map(
      (String key, Object? value) =>
          MapEntry<String, dynamic>(key, _resolveValue(value)),
    );
  }

  Object? _resolveValue(Object? value) {
    if (identical(value, serverTimestamp)) return DateTime.now().toUtc();
    if (value is Map) {
      return value.map(
        (Object? key, Object? v) =>
            MapEntry<String, Object?>(key.toString(), _resolveValue(v)),
      );
    }
    if (value is List) return value.map(_resolveValue).toList();
    return value;
  }

  Map<String, dynamic>? _clone(Map<String, dynamic>? source) {
    if (source == null) return null;
    return source.map(
      (String key, Object? value) =>
          MapEntry<String, dynamic>(key, _deepCopy(value)),
    );
  }

  Object? _deepCopy(Object? value) {
    if (value is Map) {
      return value.map(
        (Object? key, Object? v) =>
            MapEntry<String, Object?>(key.toString(), _deepCopy(v)),
      );
    }
    if (value is List) return value.map(_deepCopy).toList();
    return value;
  }

  // -------------------------------------------------------- json (de)coding

  Map<String, dynamic> _encodeMap(Map<String, dynamic> data) {
    return data.map(
      (String key, Object? value) =>
          MapEntry<String, dynamic>(key, _encode(value)),
    );
  }

  Object? _encode(Object? value) {
    if (value is DateTime) {
      return <String, dynamic>{'__dt': value.toIso8601String()};
    }
    if (value is Map) {
      return value.map(
        (Object? key, Object? v) =>
            MapEntry<String, Object?>(key.toString(), _encode(v)),
      );
    }
    if (value is List) return value.map(_encode).toList();
    return value;
  }

  Map<String, dynamic> _decodeMap(Map<dynamic, dynamic> data) {
    return data.map(
      (Object? key, Object? value) =>
          MapEntry<String, dynamic>(key.toString(), _decode(value)),
    );
  }

  Object? _decode(Object? value) {
    if (value is Map) {
      if (value.length == 1 && value.containsKey('__dt')) {
        return DateTime.tryParse(value['__dt'].toString()) ?? DateTime.now();
      }
      return _decodeMap(value);
    }
    if (value is List) return value.map(_decode).toList();
    return value;
  }
}
