import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/note_reading_view.dart';

const _content = 'Just a short note body.';

Future<void> _pumpAt(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    const MaterialApp(
      home: Scaffold(body: NoteReadingView(content: _content)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'on a normal desktop width, content is not squeezed down to the old 720px cap',
      (tester) async {
    await _pumpAt(tester, 1300);

    final boxes = tester.widgetList<ConstrainedBox>(find.byType(ConstrainedBox));
    // Plenty of room at this width - the old hardcoded cap would have
    // forced this down to 720 regardless of how wide the window actually is.
    expect(boxes.any((b) => b.constraints.maxWidth > 720), isTrue);
  });

  testWidgets('on a very wide window, content still caps at a readable width',
      (tester) async {
    await _pumpAt(tester, 1800);

    final boxes = tester.widgetList<ConstrainedBox>(find.byType(ConstrainedBox));
    // Still bounded - an uncapped line length on a very wide window would
    // hurt readability just as much as the old fixed 720 hurt a normal one.
    expect(
      boxes.any((b) => b.constraints.maxWidth < 1800 && b.constraints.maxWidth > 720),
      isTrue,
    );
  });
}
