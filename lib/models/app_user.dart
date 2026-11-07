import 'package:meeting_minutes_ai/core/utils/map_readers.dart';

/// A user profile document (`users/{uid}`).
class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.createdAt,
    this.jobTitle,
    this.photoUrl,
    this.lastLoginAt,
    this.notificationsEnabled = true,
  });

  final String uid;
  final String name;
  final String email;
  final DateTime createdAt;
  final String? jobTitle;
  final String? photoUrl;
  final DateTime? lastLoginAt;
  final bool notificationsEnabled;

  String get displayName => name.trim().isEmpty ? email : name;

  factory AppUser.fromMap(String uid, Map<String, dynamic> map) {
    return AppUser(
      uid: readString(map['uid'], uid),
      name: readString(
        map['name'],
        readString(map['displayName'], 'New member'),
      ),
      email: readString(map['email']),
      createdAt: readDate(map['createdAt']) ?? DateTime.now(),
      jobTitle: readNullableString(map['jobTitle']),
      photoUrl: readNullableString(map['photoUrl']),
      lastLoginAt: readDate(map['lastLoginAt']),
      notificationsEnabled: readBool(
        map['notificationsEnabled'],
        fallback: true,
      ),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'uid': uid,
    'name': name,
    'email': email,
    'createdAt': createdAt,
    'jobTitle': jobTitle,
    'photoUrl': photoUrl,
    'lastLoginAt': lastLoginAt,
    'notificationsEnabled': notificationsEnabled,
  };

  AppUser copyWith({
    String? name,
    String? jobTitle,
    String? photoUrl,
    DateTime? lastLoginAt,
    bool? notificationsEnabled,
  }) {
    return AppUser(
      uid: uid,
      name: name ?? this.name,
      email: email,
      createdAt: createdAt,
      jobTitle: jobTitle ?? this.jobTitle,
      photoUrl: photoUrl ?? this.photoUrl,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    );
  }
}
