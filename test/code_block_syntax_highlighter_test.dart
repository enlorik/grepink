import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/code_block_syntax_highlighter.dart';

const _base = TextStyle(fontFamily: 'monospace', color: Colors.black);

String _flattenText(TextSpan s) =>
    (s.text ?? '') +
    (s.children ?? const []).whereType<TextSpan>().map(_flattenText).join();

bool _hasDistinctColor(TextSpan s) {
  if (s.style?.color != null && s.style!.color != _base.color) return true;
  return (s.children ?? const []).whereType<TextSpan>().any(_hasDistinctColor);
}

void main() {
  group('fencedCodeLanguages', () {
    test('reads the info string of each opening fence, in order', () {
      const markdown = '```python\nx = 1\n```\n\ntext\n\n```\nplain\n```\n\n'
          '```js\nconst y = 2;\n```';
      expect(fencedCodeLanguages(markdown), ['python', null, 'js']);
    });

    test('ignores fences inside a fence of a different marker', () {
      const markdown = '~~~\n```not a real fence close~~~\n~~~';
      expect(fencedCodeLanguages(markdown), [null]);
    });
  });

  group('CodeBlockSyntaxHighlighter', () {
    test('an explicit language hint is honored instead of guessed from content',
        () {
      // A short, ambiguous snippet that auto-detection has been observed to
      // misclassify (eg. as "ebnf") when given no language hint at all.
      final highlighter = CodeBlockSyntaxHighlighter(_base, ['javascript']);
      final span = highlighter.format('const x = "hello";');

      expect(_flattenText(span), 'const x = "hello";');
      expect(_hasDistinctColor(span), isTrue);
    });

    test('matches each successive block to its own language in document order',
        () {
      final highlighter = CodeBlockSyntaxHighlighter(_base, ['python', null]);
      final first = highlighter.format('def greet():\n    pass');
      final second = highlighter.format('SELECT * FROM users;');

      expect(_flattenText(first), 'def greet():\n    pass');
      expect(_flattenText(second), 'SELECT * FROM users;');
    });

    test('a block past the end of the language list falls back to auto-detect',
        () {
      final highlighter = CodeBlockSyntaxHighlighter(_base, const []);
      expect(
        () => highlighter.format('just some plain text'),
        returnsNormally,
      );
    });
  });
}
