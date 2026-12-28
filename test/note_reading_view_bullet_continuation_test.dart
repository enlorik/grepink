import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

void main() {
  testWidgets(
      'a plain paragraph right after a bullet is indented to read as its continuation',
      (tester) async {
    const content = '- Variables & Types: short-lived bindings.\n\n'
        'Core types include int, float, str, bool, and NoneType.';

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

    final bulletInset =
        (paddingFor(0).padding as EdgeInsets).left;
    final continuationInset =
        (paddingFor(1).padding as EdgeInsets).left;

    // The plain paragraph must not sit flush at the left margin like an
    // unrelated top-level paragraph would - it should be visually nested
    // under the bullet above it, without becoming a bullet itself.
    expect(continuationInset, greaterThan(bulletInset));
    expect(find.textContaining('Core types include'), findsOneWidget);
    // Exactly the first block's own bullet glyph - the continuation
    // paragraph must not get a second bullet of its own.
    expect(find.text('•'), findsOneWidget);
  });

  testWidgets(
      'an unrelated paragraph after a heading is not indented as a continuation',
      (tester) async {
    const content = '# Section\n\nJust an ordinary paragraph.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    final padding = tester.widget<Padding>(
      find.descendant(
        of: find.byKey(const ValueKey('note-passage-1')),
        matching: find.byType(Padding),
      ),
    );
    expect((padding.padding as EdgeInsets).left, 0.0);
  });

  testWidgets(
      'consecutive bullets sit tight; a bullet right after a heading keeps its gap',
      (tester) async {
    const content = '# Section\n\n'
        '- First bullet.\n'
        '- Second bullet.\n'
        '- Third bullet.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: NoteReadingView(content: content)),
      ),
    );
    await tester.pumpAndSettle();

    double topPaddingFor(int index) => (tester
            .widget<Padding>(
              find.descendant(
                of: find.byKey(ValueKey('note-passage-$index')),
                matching: find.byType(Padding),
              ),
            )
            .padding as EdgeInsets)
        .top;

    // Block 0 is the heading, block 1 is the first bullet right after it -
    // that transition keeps its normal spacing.
    final headingToFirstBullet = topPaddingFor(1);
    // Blocks 2 and 3 are bullets stacked directly on another bullet - those
    // should be visibly tighter, not spaced the same as a block transition.
    final bulletToBullet = topPaddingFor(2);

    expect(bulletToBullet, lessThan(headingToFirstBullet));
  });
}
