/// Firestore paths in one place, so no service builds paths by hand.
///
/// Schema (see docs/FIRESTORE_SCHEMA.md):
///   users/{uid}
///   groups/{groupId}
///   groups/{groupId}/members/{uid}
///   meetings/{meetingId}
///   transcripts/{meetingId}
///   decisions/{decisionId}
///   actionItems/{actionItemId}
abstract final class Db {
  static const String users = 'users';
  static const String groups = 'groups';
  static const String meetings = 'meetings';
  static const String transcripts = 'transcripts';
  static const String decisions = 'decisions';
  static const String actionItems = 'actionItems';

  static String user(String uid) => '$users/$uid';

  static String group(String groupId) => '$groups/$groupId';

  static String groupMembers(String groupId) => '$groups/$groupId/members';

  static String groupMember(String groupId, String uid) =>
      '$groups/$groupId/members/$uid';

  static String meeting(String meetingId) => '$meetings/$meetingId';

  static String transcript(String meetingId) => '$transcripts/$meetingId';

  static String decision(String decisionId) => '$decisions/$decisionId';

  static String actionItem(String actionItemId) => '$actionItems/$actionItemId';
}
