import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

void main() {
  EdgeInsets paddingFor(WidgetTester tester, int index) {
    final padding = tester.widgetList<Padding>(
      find.descendant(
        of: find.byKey(ValueKey('note-passage-$index')),
        matching: find.byType(Padding),
      ),
    );
    return padding.first.padding as EdgeInsets;
  }

  testWidgets(
      'a directory-link line right after a fenced code block gets extra top padding',
      (tester) async {
    const content = '```\ncode here\n```\n\n- Rust — https://example.com';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    final afterCodeBlock = paddingFor(tester, 1).top;

    // Clearly bigger than the normal 4px flat passage gap - the code
    // block's hard box edge needs visible breathing room, not the same
    // spacing used between any two ordinary paragraphs.
    expect(afterCodeBlock, greaterThan(4.0));
  });

  testWidgets(
      'a plain paragraph right after a fenced code block gets extra top padding',
      (tester) async {
    const content = '```\ncode here\n```\n\nJust an ordinary paragraph.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    final afterCodeBlock = paddingFor(tester, 1).top;
    expect(afterCodeBlock, greaterThan(4.0));
  });

  testWidgets('two ordinary consecutive paragraphs keep the normal 4px gap',
      (tester) async {
    const content = 'First paragraph.\n\nSecond paragraph.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    expect(paddingFor(tester, 1).top, 4.0);
  });
}
