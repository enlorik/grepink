import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/services/source_page_loader.dart';
import 'package:grepink/widgets/source_page_reader.dart';

// Matches the evidence sidebar's real width (SizedBox(width: 420) in
// note_editor_screen.dart) minus its own padding - a real cited table has to
// fit here, not just in the much wider main note column.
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
      'a cited excerpt containing a real table renders an actual Table, not plain text',
      (tester) async {
    final page = parseSourcePage(_tableHtml);
    final tableSection =
        page.sections.firstWhere((s) => s.markdown.contains('|'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SourcePageReader(
            url: 'https://example.com/concurrency',
            passage: tableSection.markdown,
            savedExcerpt: tableSection.markdown,
            loader: _FixedLoader(page),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Table), findsWidgets);
  });

  testWidgets(
      'a 3-column cited table fits inside the evidence sidebar width with every column visible',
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
