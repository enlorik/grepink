import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/services/source_page_loader.dart';
import 'package:grepink/widgets/reading_markdown_style.dart';
import 'package:grepink/widgets/source_page_reader.dart';

const _wideTable = '''
| Model | Memory sharing | Failure isolation | Typical use case |
| --- | --- | --- | --- |
| OS threads | Shared address space | Weak, one thread crash can take down the process | CPU-bound parallel work within a single process |
| Actors | None, message passing only | Strong, a crashed actor is isolated and restartable | Fault-tolerant distributed systems |
''';

const _smallTable = '''
| A | B |
| --- | --- |
| 1 | 2 |
''';

Future<void> _pumpTable(WidgetTester tester, String markdown, double width) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: Builder(
              builder: (context) => MarkdownBody(
                data: markdown,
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

// Matches the evidence sidebar's real width (SizedBox(width: 420) in
// note_editor_screen.dart) minus its own padding - a cited table has to fit
// here, not just in the much wider main note column.
const _evidencePaneWidth = 420.0 - 40;

const _tableHtml = '<title>Concurrency</title><main><h1>Concurrency</h1>'
    '<table>'
    '<tr><th>Model</th><th>Memory sharing</th><th>Failure isolation</th></tr>'
    '<tr><td>OS threads</td><td>Shared address space</td><td>Weak, one crash can take down the process</td></tr>'
    '<tr><td>Actors</td><td>None, message passing only</td><td>Strong, isolated and restartable</td></tr>'
    '</table></main>';

class _FixedLoader implements SourcePageLoader {
  final SourcePage page;
  _FixedLoader(this.page);
  @override
  Future<SourcePage> load(String url) async => page;
}

void main() {
  testWidgets(
      'a wide 4-column table shrinks to fit a ~650px container instead of scrolling off screen',
      (tester) async {
    await _pumpTable(tester, _wideTable, 650);
    expect(find.byType(Scrollbar), findsNothing);
    final tableSize = tester.getSize(find.byType(Table));
    expect(tableSize.width, lessThanOrEqualTo(650));
  });

  testWidgets(
      'columns stay proportional to their content instead of forced equal',
      (tester) async {
    await _pumpTable(tester, _wideTable, 650);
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

  testWidgets(
      'a small table in an ample-width container is not stretched to fill the extra space',
      (tester) async {
    await _pumpTable(tester, _smallTable, 1400);
    final tableSize = tester.getSize(find.byType(Table));
    expect(tableSize.width, lessThan(1400));
  });

  testWidgets(
      'a cited table in the evidence sidebar shows every column, not just the first one or two',
      (tester) async {
    final page = parseSourcePage(_tableHtml);
    final tableSection =
        page.sections.firstWhere((s) => s.markdown.contains('|'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: _evidencePaneWidth,
              child: SourcePageReader(
                url: 'https://example.com/concurrency',
                passage: tableSection.markdown,
                savedExcerpt: tableSection.markdown,
                loader: _FixedLoader(page),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Scrollbar), findsNothing);
    expect(find.text('Model'), findsOneWidget);
    expect(find.text('Memory sharing'), findsOneWidget);
    // The 3rd column used to be entirely clipped off-screen in this narrow
    // sidebar before tables were made to shrink to fit their container.
    expect(find.text('Failure isolation'), findsOneWidget);
    final tableSize = tester.getSize(find.byType(Table));
    expect(tableSize.width, lessThanOrEqualTo(_evidencePaneWidth));
  });
}
