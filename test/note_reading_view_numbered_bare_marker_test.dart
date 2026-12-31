import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

void main() {
  testWidgets(
      'a bare numbered marker with its text on the next line renders on the same visual line',
      (tester) async {
    const content = '1.\nFirst step explanation goes here.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    final markerTop = tester.getTopLeft(find.text('1.')).dy;
    final textTop =
        tester.getTopLeft(find.textContaining('First step explanation')).dy;

    expect(markerTop, textTop);
  });

  testWidgets('a plain "1. text" item is unaffected', (tester) async {
    const content = '1. First item';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    final markerTop = tester.getTopLeft(find.text('1.')).dy;
    final textTop = tester.getTopLeft(find.text('First item')).dy;

    expect(markerTop, textTop);
  });

  testWidgets(
      'a textless numbered item wrapping only a nested list keeps its sub-items',
      (tester) async {
    const content = '1. \n'
        '  1. Sub point one\n'
        '  2. Sub point two\n'
        '2. Second top-level point';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sub point one'), findsOneWidget);
    expect(find.text('Sub point two'), findsOneWidget);
    expect(find.text('Second top-level point'), findsOneWidget);
  });
}
