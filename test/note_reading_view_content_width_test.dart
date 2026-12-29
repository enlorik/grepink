import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

void main() {
  Future<Size> contentWidthAt(WidgetTester tester, Size windowSize) async {
    await tester.binding.setSurfaceSize(windowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: 'Just a note.')),
      ),
    );
    await tester.pumpAndSettle();
    final box = find.ancestor(
      of: find.byKey(const ValueKey('note-passage-0')),
      matching: find.byType(ConstrainedBox),
    );
    expect(box, findsOneWidget);
    return tester.getSize(box);
  }

  testWidgets(
      'content column widens past the old 720 cap on a normal desktop window',
      (tester) async {
    final size = await contentWidthAt(tester, const Size(1300, 900));
    expect(size.width, greaterThan(720));
  });

  testWidgets(
      'content column stays capped well short of the full window on a very wide window',
      (tester) async {
    final size = await contentWidthAt(tester, const Size(1800, 900));
    expect(size.width, lessThan(1000));
    expect(size.width, greaterThan(720));
  });
}
