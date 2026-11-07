/// Backend-agnostic query primitives.
///
/// The services are written once against [StoreQuery] and work identically on
/// Firestore and on the in-memory sandbox used when Firebase is not configured.
library;

/// Marker written into a document to request the server timestamp.
const ServerTimestamp serverTimestamp = ServerTimestamp();

class ServerTimestamp {
  const ServerTimestamp();
}

enum StoreFilterOp {
  isEqualTo,
  isNotEqualTo,
  isGreaterThan,
  isGreaterThanOrEqualTo,
  isLessThan,
  isLessThanOrEqualTo,
  arrayContains,
  arrayContainsAny,
  whereIn,
}

class StoreFilter {
  const StoreFilter(this.field, this.op, this.value);

  final String field;
  final StoreFilterOp op;
  final Object? value;

  StoreFilter equalTo(Object? v) =>
      StoreFilter(field, StoreFilterOp.isEqualTo, v);
}

class StoreOrder {
  const StoreOrder(this.field, {this.descending = false});

  final String field;
  final bool descending;
}

class StoreQuery {
  const StoreQuery(
    this.collectionPath, {
    this.filters = const <StoreFilter>[],
    this.orderBy,
    this.limit,
  });

  /// `meetings` or `groups/abc/members`.
  final String collectionPath;
  final List<StoreFilter> filters;
  final StoreOrder? orderBy;
  final int? limit;

  StoreQuery where(String field, StoreFilterOp op, Object? value) => StoreQuery(
    collectionPath,
    filters: <StoreFilter>[...filters, StoreFilter(field, op, value)],
    orderBy: orderBy,
    limit: limit,
  );

  StoreQuery order(String field, {bool descending = false}) => StoreQuery(
    collectionPath,
    filters: filters,
    orderBy: StoreOrder(field, descending: descending),
    limit: limit,
  );

  StoreQuery take(int count) => StoreQuery(
    collectionPath,
    filters: filters,
    orderBy: orderBy,
    limit: count,
  );

  /// Firestore rejects `whereIn` / `arrayContainsAny` with an empty list, so the
  /// data stores short-circuit such queries.
  bool get isImpossible => filters.any((StoreFilter f) {
    if (f.op == StoreFilterOp.whereIn ||
        f.op == StoreFilterOp.arrayContainsAny) {
      return f.value is List && (f.value! as List).isEmpty;
    }
    return false;
  });
}

class StoreDocument {
  const StoreDocument(this.id, this.data);

  final String id;
  final Map<String, dynamic> data;

  String? get groupId => data['groupId'] as String?;
}

class StoreWrite {
  const StoreWrite.set(
    this.path,
    Map<String, dynamic> data, {
    this.merge = false,
  }) : type = StoreWriteType.set,
       _data = data;

  const StoreWrite.update(this.path, Map<String, dynamic> data)
    : type = StoreWriteType.update,
      merge = false,
      _data = data;

  const StoreWrite.delete(this.path)
    : type = StoreWriteType.delete,
      merge = false,
      _data = const <String, dynamic>{};

  final StoreWriteType type;
  final String path;
  final bool merge;
  final Map<String, dynamic> _data;

  Map<String, dynamic> get data => _data;
}

enum StoreWriteType { set, update, delete }
