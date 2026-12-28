import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/models/grounded_answer.dart';
import 'package:grepink/services/note_source_document.dart';

void main() {
  test('old sourced bold fragments join for display while keeping every URL',
      () {
    const stored =
        '- **Sized vs. [Source](https://one.example)\n- Unsized:** types. [Source](https://two.example)';
    final rendered = NoteSourceDocument.visibleMarkdown(stored);
    expect(rendered,
        '- **Sized vs. [Source](https://one.example) Unsized:** types. [Source](https://two.example)');
    expect(stored, contains('\n- Unsized:'));
    expect(NoteSourceDocument.visibleMarkdown('```\n$stored\n```'),
        '```\n$stored\n```');
    const valid =
        '- **One** [Source](https://one.example)\n- **Two** [Source](https://two.example)';
    expect(NoteSourceDocument.visibleMarkdown(valid), valid);
  });

  test('editable document text preserves spaces around metadata separators',
      () {
    const text = '  Draft ends with a space ';
    final metadata = NoteSourceDocument.encode([
      const GroundedAnswerCitation(
          id: '1', title: 'A', url: 'https://example.com')
    ]);
    expect(
        NoteSourceDocument.withoutMetadata('$text\n\n$metadata', trim: false),
        text);
    expect(
        NoteSourceDocument.withoutMetadata('$text\n\n$metadata'), text.trim());
  });

  test('legacy double bullets normalize only for display outside code', () {
    const document = '- * A fact\n\n```\n- * Code stays exact\n```\n\n* * *';
    expect(NoteSourceDocument.visibleMarkdown(document),
        '* A fact\n\n```\n- * Code stays exact\n```\n\n* * *');
    expect(document, startsWith('- *'));
  });

  test('saved excerpts survive note text round-trip without visible metadata',
      () {
    const citation = GroundedAnswerCitation(
        id: '1',
        title: 'Rust types',
        url: 'https://doc.rust-lang.org/reference/types.html',
        snippet: '**Scalar** types include integers.');
    final document =
        '# Types\n\n[Source](${citation.url})\n\n${NoteSourceDocument.encode([
          citation
        ])}';
    final reopened = NoteSourceDocument.sources(document).single;
    expect(reopened.snippet, citation.snippet);
    expect(reopened.url, citation.url);
    expect(NoteSourceDocument.visibleMarkdown(document),
        isNot(contains('grepink-sources')));
    expect(NoteSourceDocument.visibleMarkdown(document), contains('[Source]'));
  });
  test('malformed metadata and old notes remain readable', () {
    expect(NoteSourceDocument.sources('<!-- grepink-sources:invalid= -->'),
        isEmpty);
    expect(NoteSourceDocument.visibleMarkdown('- Rust — https://example.com'),
        '- [Rust](<https://example.com>)');
  });

  test('a directory-style link line inside a fenced code block stays literal',
      () {
    const document = '- Rust — https://example.com\n'
        '```\n'
        '- Rust — https://example.com\n'
        '```';
    expect(
        NoteSourceDocument.visibleMarkdown(document),
        '- [Rust](<https://example.com>)\n'
        '```\n'
        '- Rust — https://example.com\n'
        '```');
  });
  test(
      'fenced content survives visibleMarkdown byte-for-byte, regardless of what it contains',
      () {
    // This is the structural guarantee the fence-leak bug depended on
    // every individual transform remembering to honor by itself (and
    // which one of them silently stopped doing, more than once): no
    // matter what display-only rewriting visibleMarkdown does elsewhere,
    // or gains in the future, a fenced block's exact text must come back
    // out unchanged. Covers plain, legacy-directory-link-shaped, and
    // arbitrary unrelated content - not just the one known pattern.
    for (final fenceBody in [
      '- Rust — https://example.com',
      'const x = "hello"; // see https://example.com',
      '**bold** _italic_ [a link](https://example.com)',
      '- * a legacy bullet-in-bullet line',
      'plain text with no special characters at all',
    ]) {
      for (final marker in ['```', '~~~']) {
        final document = '$marker\n$fenceBody\n$marker';
        expect(
          NoteSourceDocument.visibleMarkdown(document),
          document,
          reason: 'fence marker "$marker" with body "$fenceBody"',
        );
      }
    }
  });

  test('a fenced block with a language tag stays literal', () {
    const document = '```python\n- Rust — https://example.com\n```';
    expect(NoteSourceDocument.visibleMarkdown(document), document);
  });

  test('multiple fences each stay literal, with real content linkified between them',
      () {
    const document = '```\ncode one\n```\n\n'
        '- Rust — https://example.com\n\n'
        '```\ncode two\n```';
    final rendered = NoteSourceDocument.visibleMarkdown(document);
    expect(rendered, contains('```\ncode one\n```'));
    expect(rendered, contains('```\ncode two\n```'));
    // The directory link genuinely sitting *between* the two fences is not
    // inside either of them, so it's still meant to be linkified.
    expect(rendered, contains('- [Rust](<https://example.com>)'));
  });

  test('an unterminated fence is not dropped and stays literal', () {
    const document = 'Intro text.\n```\n- Rust — https://example.com';
    final rendered = NoteSourceDocument.visibleMarkdown(document);
    expect(rendered, contains('- Rust — https://example.com'));
    expect(rendered, isNot(contains('[Rust](')));
  });

  test(
      'a mismatched fence character inside a code block does not end the fence early',
      () {
    // Reproduces the actual regression: a ``` fenced block whose own content
    // happens to include a literal "~~~" line (eg. demonstrating tilde-fence
    // syntax, or just a divider) used to desync a fence tracker that only
    // toggled on *any* fence-shaped line without checking the marker
    // character matched the one that opened it - incorrectly treating the
    // real ``` block as closed partway through, so the directory-link line
    // still genuinely inside it got linkified anyway.
    const document = '```\n'
        '# example of tilde fences:\n'
        '~~~\n'
        '- Rust — https://example.com\n'
        '```';
    final rendered = NoteSourceDocument.visibleMarkdown(document);
    expect(rendered, document);
    expect(rendered, isNot(contains('[Rust](')));
  });

  test('duplicate heading names have distinct insertion locations', () {
    const content = '# Types\n\nOld\n\n## More\n\nOne\n\n## More\n\nTwo';
    final targets = noteInsertionTargets(content);
    final additions = targets.where((t) => t.label == 'More').toList();
    expect(additions.length, 2);
    expect(insertNoteDraft(content, 'NEW', additions.first.offset),
        contains('One\n\nNEW\n\n## More'));
    expect(insertNoteDraft(content, 'NEW', -1), endsWith('Two\n\nNEW'));
  });
  test('insertNoteDraftRange reports the exact span the draft landed at', () {
    const content = '# Types\n\nOld';
    final appended = insertNoteDraftRange(content, 'NEW body', -1);
    expect(appended.content, '# Types\n\nOld\n\nNEW body');
    expect(
      appended.content.substring(appended.start, appended.end),
      'NEW body',
    );
    final targets = noteInsertionTargets(content);
    final midOffset = targets.firstWhere((t) => t.label == 'Types').offset;
    final mid = insertNoteDraftRange(content, 'Mid body', midOffset);
    expect(
      mid.content.substring(mid.start, mid.end),
      'Mid body',
    );
    expect(insertNoteDraft(content, 'Mid body', midOffset), mid.content);
  });
  test('headings inside code never become insertion targets', () {
    final targets = noteInsertionTargets('# Real\n```\n## code\n```\n## Next');
    expect(targets.map((t) => t.label), ['End of note', 'Real', 'Next']);
  });

  test('preview splits a leading heading from the rest, both markdown-free',
      () {
    final preview = NoteSourceDocument.preview(
      '## New knowledge\n\nCore types include int, float, str, bool.',
    );
    expect(preview.heading, 'New knowledge');
    expect(preview.body, 'Core types include int, float, str, bool.');
  });

  test('preview has no heading when content starts with a plain paragraph',
      () {
    final preview = NoteSourceDocument.preview('Just a plain note body.');
    expect(preview.heading, isNull);
    expect(preview.body, 'Just a plain note body.');
  });

  test('preview strips bullet/bold/link syntax from the body', () {
    final preview = NoteSourceDocument.preview(
      '- **Ownership** is checked at compile time [Source](https://example.com)',
    );
    expect(preview.heading, isNull);
    expect(
      preview.body,
      'Ownership is checked at compile time',
    );
  });
}
