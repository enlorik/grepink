import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

void main() {
  testWidgets(
      'pressing Enter while editing a passage inserts a newline instead of ending the edit',
      (tester) async {
    var document = 'First line of the passage.';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => NoteReadingView(
              content: document,
              editable: true,
              onChanged: (value) => setState(() => document = value),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('note-passage-0')));
    await tester.pump();

    final field = tester.widget<TextField>(
      find.byKey(const Key('active-passage-editor')),
    );
    expect(field.textInputAction, isNot(TextInputAction.done));

    // Place the cursor at the end and press plain Enter (no modifier).
    await tester.enterText(
      find.byKey(const Key('active-passage-editor')),
      'First line of the passage.',
    );
    await tester.testTextInput.receiveAction(TextInputAction.newline);
    await tester.pump();

    // Still editing - a plain Enter must not have ended the edit.
    expect(find.byKey(const Key('active-passage-editor')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('active-passage-editor')),
      'First line of the passage.\nSecond line typed right after Enter.',
    );
    await tester.pump();

    expect(
      document,
      contains('First line of the passage.\nSecond line typed right after Enter.'),
    );
  });
}
