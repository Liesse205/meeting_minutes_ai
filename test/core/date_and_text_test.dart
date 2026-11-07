import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_minutes_ai/core/utils/date_helpers.dart';
import 'package:meeting_minutes_ai/core/utils/text_helpers.dart';

void main() {
  group('AppDate', () {
    test('formats a duration with and without hours', () {
      expect(AppDate.duration(const Duration(seconds: 65)), '1:05');
      expect(
        AppDate.duration(const Duration(hours: 1, minutes: 2, seconds: 3)),
        '1:02:03',
      );
    });

    test('flags overdue dates but not completed work', () {
      final DateTime yesterday = DateTime.now().subtract(
        const Duration(days: 1),
      );
      expect(AppDate.isOverdue(yesterday), isTrue);
      expect(AppDate.isOverdue(yesterday, isDone: true), isFalse);
      expect(AppDate.isOverdue(null), isFalse);
    });

    test('builds readable deadlines', () {
      final DateTime today = DateTime.now();
      expect(AppDate.dueLabel(today), 'Due today');
      expect(
        AppDate.dueLabel(today.add(const Duration(days: 1))),
        'Due tomorrow',
      );
      expect(
        AppDate.dueLabel(today.subtract(const Duration(days: 2))),
        '2 days overdue',
      );
      expect(AppDate.dueLabel(null), 'No deadline');
    });

    test('parses ISO dates and rejects placeholders', () {
      expect(AppDate.tryParseIso('2026-03-14'), DateTime(2026, 3, 14));
      expect(AppDate.tryParseIso('unspecified'), isNull);
      expect(AppDate.tryParseIso(null), isNull);
    });
  });

  group('TextHelpers', () {
    test('initials handle one and two names', () {
      expect(TextHelpers.initials('Maria Santos'), 'MS');
      expect(TextHelpers.initials('Grace'), 'G');
      expect(TextHelpers.initials(''), '?');
    });

    test('keywords remove filler words', () {
      final List<String> keywords = TextHelpers.keywords(
        'What did we decide about the budget for the launch?',
      );
      expect(keywords, contains('budget'));
      expect(keywords, contains('launch'));
      expect(keywords, isNot(contains('what')));
      expect(keywords, isNot(contains('about')));
    });

    test('tokens drop punctuation and short words', () {
      expect(TextHelpers.tokens('Launch, delay; budget!'), <String>[
        'launch',
        'delay',
        'budget',
      ]);
    });

    test('pluralise handles singular and plural', () {
      expect(TextHelpers.pluralise(1, 'task'), '1 task');
      expect(TextHelpers.pluralise(3, 'task'), '3 tasks');
      expect(TextHelpers.pluralise(2, 'person', plural: 'people'), '2 people');
    });
  });
}
