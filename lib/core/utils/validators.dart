/// Pure, reusable form validators.
///
/// They return `null` when the value is valid and a human readable message
/// otherwise, which is exactly what [TextFormField.validator] expects. Keeping
/// them free of Flutter widgets makes them unit-testable.
abstract final class Validators {
  static const int minPasswordLength = 8;

  static final RegExp _emailPattern = RegExp(
    r'^[a-zA-Z0-9.!#$%&’*+/=?^_`{|}~-]+@[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$',
  );

  static String? required(String? value, {String field = 'This field'}) {
    if (value == null || value.trim().isEmpty) return '$field is required';
    return null;
  }

  static String? name(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) return 'Please enter your full name';
    if (text.length < 2) return 'Name must be at least 2 characters';
    if (text.length > 60) return 'Name must be under 60 characters';
    return null;
  }

  static String? email(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) return 'Please enter your email address';
    if (!_emailPattern.hasMatch(text)) return 'Enter a valid email address';
    return null;
  }

  static String? password(String? value) {
    final String text = value ?? '';
    if (text.isEmpty) return 'Please enter a password';
    if (text.length < minPasswordLength) {
      return 'Password must be at least $minPasswordLength characters';
    }
    if (!text.contains(RegExp(r'[A-Za-z]')) ||
        !text.contains(RegExp(r'[0-9]'))) {
      return 'Use at least one letter and one number';
    }
    return null;
  }

  /// Login only checks that something was typed: the server is the authority on
  /// whether the credentials are correct, and older accounts may predate the
  /// current password policy.
  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) return 'Please enter your password';
    return null;
  }

  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != original) return 'Passwords do not match';
    return null;
  }

  static String? groupName(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) return 'Group name is required';
    if (text.length < 3) return 'Group name must be at least 3 characters';
    if (text.length > 60) return 'Group name must be under 60 characters';
    return null;
  }

  static String? meetingTitle(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) return 'Meeting title is required';
    if (text.length < 3) return 'Title must be at least 3 characters';
    if (text.length > 120) return 'Title must be under 120 characters';
    return null;
  }

  static String? optionalMaxLength(
    String? value,
    int max, {
    String field = 'This field',
  }) {
    if (value != null && value.trim().length > max) {
      return '$field must be under $max characters';
    }
    return null;
  }

  static String? actionDescription(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) return 'Describe the action item';
    if (text.length < 4) return 'Description is too short';
    if (text.length > 300) return 'Description must be under 300 characters';
    return null;
  }

  static String? transcript(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) return 'Transcript cannot be empty';
    if (text.length < 40) return 'The transcript looks too short to analyse';
    return null;
  }

  static String? inviteCode(String? value) {
    final String text = (value ?? '').trim();
    if (text.isEmpty) return 'Enter an invite code';
    if (text.length < 6) return 'Invite codes are 6 characters long';
    return null;
  }
}
