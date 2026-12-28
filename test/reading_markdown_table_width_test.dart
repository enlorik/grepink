import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/reading_markdown_style.dart';

const _wideTable = '''
| Model | Memory sharing | Failure isolation | Typical use case |
| --- | --- | --- | --- |
| OS threads | Shared address space | Weak one thread crash can take down the process | CPU-bound parallel work within a single process |
| Actors | None message passing only | Strong a crashed actor is isolated and restartable | Fault-tolerant distributed systems |
''';

Future<void> _pumpTable(WidgetTester tester, double width) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: Builder(
              builder: (context) => MarkdownBody(
                data: _wideTable,
                styleSheet: readingMarkdownStyle(context),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'a wide 4-column table shrinks to fit the available width instead of overflowing',
      (tester) async {
    await _pumpTable(tester, 650);
    expect(find.byType(Scrollbar), findsNothing);
    final tableSize = tester.getSize(find.byType(Table));
    expect(tableSize.width, lessThanOrEqualTo(650));
  });

  testWidgets(
      'columns stay proportional to their content instead of forced equal',
      (tester) async {
    await _pumpTable(tester, 650);
    Size cellSize(String headerText) => tester.getSize(
          find
              .ancestor(
                of: find.text(headerText),
                matching: find.byType(Padding),
              )
              .first,
        );
    final narrow = cellSize('Model');
    final wide = cellSize('Typical use case');
    expect(wide.width, greaterThan(narrow.width));
  });

  testWidgets('a short table at ample width does not get stretched beyond its content', (
    tester,
  ) async {
    await _pumpTable(tester, 1400);
    final tableSize = tester.getSize(find.byType(Table));
    expect(tableSize.width, lessThan(1400));
  });
}
