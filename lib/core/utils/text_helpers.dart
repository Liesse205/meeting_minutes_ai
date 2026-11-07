/// Small text helpers shared by widgets and services.
abstract final class TextHelpers {
  /// "Ada Lovelace" -> "AL", "Grace" -> "G".
  static String initials(String? name) {
    final String value = (name ?? '').trim();
    if (value.isEmpty) return '?';
    final List<String> parts = value
        .split(RegExp(r'\s+'))
        .where((String p) => p.isNotEmpty)
        .toList();
    if (parts.length == 1) return parts.first.characters(1).toUpperCase();
    return (parts.first.characters(1) + parts.last.characters(1)).toUpperCase();
  }

  static String firstName(String? name) {
    final String value = (name ?? '').trim();
    if (value.isEmpty) return 'there';
    return value.split(RegExp(r'\s+')).first;
  }

  static String truncate(String value, int max) {
    if (value.length <= max) return value;
    return '${value.substring(0, max - 1).trimRight()}…';
  }

  /// Lower-case word tokens, punctuation stripped. Used by keyword search.
  static List<String> tokens(String value) {
    return value
        .toLowerCase()
        .replaceAll(RegExp(r"[^a-z0-9\u00C0-\u024F\s']"), ' ')
        .split(RegExp(r'\s+'))
        .where((String t) => t.length > 2)
        .toList();
  }

  /// Removes common English/Filipino filler words so that search is driven by
  /// meaningful terms ("what did we decide about the budget?" -> budget).
  static List<String> keywords(String query) {
    const Set<String> stopWords = <String>{
      'what',
      'when',
      'where',
      'who',
      'why',
      'how',
      'did',
      'does',
      'the',
      'and',
      'for',
      'our',
      'was',
      'were',
      'are',
      'about',
      'with',
      'that',
      'this',
      'from',
      'have',
      'has',
      'had',
      'you',
      'your',
      'we',
      'us',
      'they',
      'them',
      'any',
      'all',
      'can',
      'could',
      'should',
      'would',
      'will',
      'there',
      'their',
      'its',
      'into',
      'been',
      'being',
      'say',
      'said',
      'tell',
      'me',
      'ano',
      'ang',
      'mga',
      'sa',
      'na',
      'ng',
      'ko',
      'mo',
      'ba',
    };
    final List<String> found = tokens(query)
        .where((String t) => !stopWords.contains(t))
        .toSet()
        .toList();
    // If the query was entirely stop words, fall back to the raw tokens.
    return found.isEmpty ? tokens(query) : found;
  }

  static String capitalise(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }

  static String pluralise(int count, String singular, {String? plural}) {
    return count == 1
        ? '$count $singular'
        : '$count ${plural ?? '${singular}s'}';
  }
}

extension on String {
  String characters(int count) => length <= count ? this : substring(0, count);
}
