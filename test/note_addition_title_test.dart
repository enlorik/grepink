import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/services/note_addition.dart';

void main() {
  group('noteTopicTitle produces a short made-up label, not the question verbatim', () {
    test('terse "what is" questions stay short (existing behavior)', () {
      expect(noteTopicTitle('What is photosynthesis?', ''), 'Photosynthesis');
      expect(noteTopicTitle('Explain tuple layout', ''), 'Tuple layout');
    });

    test('conversational openers are stripped', () {
      expect(
        noteTopicTitle('Can you explain how async await works in Dart?', ''),
        isNot(startsWith('Can you')),
      );
      expect(
        noteTopicTitle("I'd like to know how borrow checking works", ''),
        isNot(startsWith("I'd like")),
      );
      expect(
        noteTopicTitle('Could you please tell me about tuple layout', ''),
        'Tuple layout',
      );
    });

    test('a long conversational question still produces a short title', () {
      final title = noteTopicTitle(
        'Can you explain how async await works under the hood in the Dart runtime and event loop?',
        '',
      );
      expect(title.split(' ').length, lessThanOrEqualTo(8));
      expect(title, isNot(contains('Can you')));
    });

    test('a heading in the answer still wins over the question', () {
      expect(
        noteTopicTitle(
          'Can you explain tuples in excruciating detail please?',
          '## Tuples\n\nBody text.',
        ),
        'Tuples',
      );
    });

    test('an empty question falls back to a generic label', () {
      expect(noteTopicTitle('', ''), 'Research notes');
    });
  });
}
