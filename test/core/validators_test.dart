import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_minutes_ai/core/utils/validators.dart';

void main() {
  group('Validators.email', () {
    test('accepts a normal address', () {
      expect(Validators.email('maria.santos@example.com'), isNull);
    });

    test('rejects a missing address', () {
      expect(Validators.email(''), 'Please enter your email address');
    });

    test('rejects an address without a domain', () {
      expect(Validators.email('maria@'), 'Enter a valid email address');
      expect(Validators.email('maria@example'), 'Enter a valid email address');
    });
  });

  group('Validators.password', () {
    test('requires letters and numbers', () {
      expect(Validators.password('abcd1234'), isNull);
      expect(
        Validators.password('abcdefgh'),
        'Use at least one letter and one number',
      );
      expect(
        Validators.password('12345678'),
        'Use at least one letter and one number',
      );
    });

    test('rejects short passwords', () {
      expect(
        Validators.password('abc123'),
        'Password must be at least ${Validators.minPasswordLength} characters',
      );
    });
  });

  test('confirmPassword requires an exact match', () {
    expect(Validators.confirmPassword('Demo1234', 'Demo1234'), isNull);
    expect(
      Validators.confirmPassword('Demo1234', 'Demo12345'),
      'Passwords do not match',
    );
  });

  test('meetingTitle enforces sensible limits', () {
    expect(Validators.meetingTitle('Sprint planning'), isNull);
    expect(
      Validators.meetingTitle('ab'),
      'Title must be at least 3 characters',
    );
    expect(
      Validators.meetingTitle('a' * 121),
      'Title must be under 120 characters',
    );
  });

  test('transcript requires enough content to analyse', () {
    expect(Validators.transcript('a' * 40), isNull);
    expect(
      Validators.transcript('too short'),
      'The transcript looks too short to analyse',
    );
  });

  test('actionDescription rejects empty or tiny descriptions', () {
    expect(Validators.actionDescription('Send the brief'), isNull);
    expect(Validators.actionDescription('abc'), 'Description is too short');
  });
}
