/// Defensive readers for loosely-typed map data coming from Firestore or from
/// the AI response. Firestore returns [DateTime] for timestamps (normalised by
/// the data store) and the AI returns strings, so every model uses these.
library;

DateTime? readDate(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String) {
    final String text = value.trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text) ?? _parseLooseDate(text);
  }
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is Map) {
    final Object? seconds = value['seconds'] ?? value['_seconds'];
    if (seconds is int) {
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toUtc();
    }
    final Object? iso = value['iso'] ?? value['date'];
    if (iso != null) return readDate(iso);
  }
  return null;
}

DateTime? _parseLooseDate(String text) {
  // e.g. "12/05/2026" or "2026-05-12"
  final RegExpMatch? iso = RegExp(r'(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
  if (iso != null) {
    return DateTime.tryParse('${iso.group(1)}-${iso.group(2)}-${iso.group(3)}');
  }
  final RegExpMatch? slash = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})')
      .firstMatch(text);
  if (slash != null) {
    return DateTime(
      int.parse(slash.group(3)!),
      int.parse(slash.group(1)!),
      int.parse(slash.group(2)!),
    );
  }
  return null;
}

String readString(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  if (value is String) return value;
  return value.toString();
}

String? readNullableString(Object? value) {
  if (value == null) return null;
  final String text = value.toString().trim();
  return text.isEmpty ? null : text;
}

bool readBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is String) {
    final String lower = value.toLowerCase();
    if (lower == 'true' || lower == 'yes') return true;
    if (lower == 'false' || lower == 'no') return false;
  }
  if (value is num) return value != 0;
  return fallback;
}

int readInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double readDouble(Object? value, {double fallback = 0}) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? fallback;
  return fallback;
}

List<String> readStringList(Object? value) {
  if (value == null) return const <String>[];
  if (value is List) {
    return value
        .map((Object? item) {
          if (item is Map) {
            return readString(
              item['name'] ?? item['text'] ?? item['label'] ?? item['id'],
            );
          }
          return readString(item);
        })
        .where((String item) => item.trim().isNotEmpty)
        .toList();
  }
  if (value is String && value.trim().isNotEmpty) return <String>[value.trim()];
  return const <String>[];
}

List<Map<String, dynamic>> readMapList(Object? value) {
  if (value is! List) return const <Map<String, dynamic>>[];
  return value
      .whereType<Map>()
      .map(
        (Map item) =>
            item.map((Object? key, Object? v) => MapEntry(key.toString(), v)),
      )
      .toList();
}
