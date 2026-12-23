import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

void main() {
  testWidgets(
      'tapping near the start of a long passage places the caret near the tap, not at the end',
      (tester) async {
    const content =
        'Rust combines values without hiding how they are stored, '
        'unlike most languages that default to boxing everything on the heap.';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoteReadingView(
            content: content,
            editable: true,
            onChanged: (_) {},
          ),
        ),
      ),
    );

    final passageBox =
        tester.getRect(find.byKey(const ValueKey('note-passage-0')));
    // Tap near the very start of the rendered text (first few characters),
    // not the middle/end - a word processor places the caret where you
    // actually clicked.
    await tester.tapAt(Offset(passageBox.left + 8, passageBox.top + 10));
    await tester.pump();

    final controller = tester
        .widget<TextField>(find.byKey(const Key('active-passage-editor')))
        .controller!;

    expect(controller.text, content);
    // Must land near the tap (well before the end), not collapsed at
    // text.length as it would if the tap position were ignored.
    expect(controller.selection.baseOffset, lessThan(15));
  });
}
