import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/services/note_question_session.dart';

void main() {
  test('fresh requests omit history and accepted fresh answers reset it', () {
    final session = NoteQuestionSession();
    expect(session.hasHistory, isFalse);
    session.accept(
      'Rust types?',
      'Scalar and compound.',
      NoteQuestionMode.fresh,
    );
    expect(session.request('Tuples?', NoteQuestionMode.fresh), 'Tuples?');
    expect(
      session.request('Tuples?', NoteQuestionMode.continuePrevious),
      contains('Scalar and compound.'),
    );
    session.accept('Kotlin?', 'Classes.', NoteQuestionMode.fresh);
    expect(
      session.request('Explain?', NoteQuestionMode.continuePrevious),
      isNot(contains('Rust')),
    );
  });
  test(
    'history is bounded and requesting alone never mutates accepted turns',
    () {
      final session = NoteQuestionSession();
      session.request('Failed request', NoteQuestionMode.fresh);
      expect(session.hasHistory, isFalse);
      for (var i = 0; i < 20; i++) {
        session.accept(
          'Question $i',
          'Answer $i ${'x' * 5000}',
          NoteQuestionMode.continuePrevious,
        );
      }
      final prompt = session.request(
        'Next?',
        NoteQuestionMode.continuePrevious,
      );
      expect(prompt.length, lessThan(8500));
      expect(prompt, contains('Answer 19'));
      expect(prompt, isNot(contains('Answer 0 ')));
      expect(prompt, contains('Current question: Next?'));
    },
  );
}
