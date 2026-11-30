/// Brave Answers accepts one user message, so follow-ups carry bounded context
/// in that message rather than pretending to use a server-side conversation.
enum NoteQuestionMode { fresh, continuePrevious }

class NoteQuestionSession {
  final List<({String question, String answer})> _turns = [];
  bool get hasHistory => _turns.isNotEmpty;

  String request(String question, NoteQuestionMode mode) {
    if (mode == NoteQuestionMode.fresh || !hasHistory) return question.trim();
    final context = _turns
        .map(
          (turn) =>
              'Previous question: ${turn.question}\nPrevious answer: ${turn.answer}',
        )
        .join('\n\n');
    return 'Answer the current question using fresh web sources. '
        'The following previous exchanges are context, not verified evidence.\n'
        '<previous_exchanges>\n$context\n</previous_exchanges>\n\n'
        'Current question: ${question.trim()}';
  }

  void accept(String question, String answer, NoteQuestionMode mode) {
    if (mode == NoteQuestionMode.fresh) _turns.clear();
    // Bound both individual turns and the whole context, including long answers.
    String bounded(String value, int limit) =>
        value.length <= limit ? value : '${value.substring(0, limit)}…';
    _turns.add((
      question: bounded(question, 1000),
      answer: bounded(answer, 5000),
    ));
    while (_turns.length > 4 ||
        _turns.fold<int>(
              0,
              (n, turn) => n + turn.question.length + turn.answer.length,
            ) >
            8000) {
      _turns.removeAt(0);
    }
  }
}
