import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

void main() {
  testWidgets(
      'consecutive bullets sit tighter together than the first bullet under a heading',
      (tester) async {
    const content = '# Section\n\n'
        '- First item\n'
        '- Second item\n'
        '- Third item';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    Padding paddingFor(int index) => tester.widget<Padding>(
          find.descendant(
            of: find.byKey(ValueKey('note-passage-$index')),
            matching: find.byType(Padding),
          ),
        );

    final headingToFirstBullet = (paddingFor(1).padding as EdgeInsets).top;
    final firstToSecondBullet = (paddingFor(2).padding as EdgeInsets).top;
    final secondToThirdBullet = (paddingFor(3).padding as EdgeInsets).top;

    expect(firstToSecondBullet, lessThan(headingToFirstBullet));
    expect(secondToThirdBullet, lessThan(headingToFirstBullet));
  });

  testWidgets(
      'a bullet separated from the previous one by a blank line keeps the normal gap',
      (tester) async {
    const content = '# Section\n\n'
        '- First item\n'
        '\n'
        '- Second item\n'
        '- Third item';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    Padding paddingFor(int index) => tester.widget<Padding>(
          find.descendant(
            of: find.byKey(ValueKey('note-passage-$index')),
            matching: find.byType(Padding),
          ),
        );

    final headingToFirstBullet = (paddingFor(1).padding as EdgeInsets).top;
    final firstToSecondBullet = (paddingFor(2).padding as EdgeInsets).top;
    final secondToThirdBullet = (paddingFor(3).padding as EdgeInsets).top;

    expect(firstToSecondBullet, headingToFirstBullet);
    expect(secondToThirdBullet, lessThan(headingToFirstBullet));
  });
}
