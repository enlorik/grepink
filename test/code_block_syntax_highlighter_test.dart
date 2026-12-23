import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/widgets/code_block_syntax_highlighter.dart';

void main() {
  test('tokens are colored distinctly from the base style', () {
    const base = TextStyle(fontFamily: 'monospace', color: Colors.black);
    final highlighter = CodeBlockSyntaxHighlighter(base);
    final span = highlighter.format(
      'def greet(name):\n    print("hello " + name)\n    return name',
    );

    String flattenText(TextSpan s) =>
        (s.text ?? '') +
        (s.children ?? const [])
            .whereType<TextSpan>()
            .map(flattenText)
            .join();
    // At least one token (eg. the "def"/"return" keyword or the string
    // literal) should pick up a theme color distinct from the plain base
    // style - proof this isn't just flat monospace text.
    bool hasDistinctColor(TextSpan s) {
      if (s.style?.color != null && s.style!.color != base.color) {
        return true;
      }
      return (s.children ?? const [])
          .whereType<TextSpan>()
          .any(hasDistinctColor);
    }

    expect(
      flattenText(span),
      'def greet(name):\n    print("hello " + name)\n    return name',
    );
    expect(hasDistinctColor(span), isTrue);
  });

  test('plain text with no recognizable tokens does not throw', () {
    final highlighter = CodeBlockSyntaxHighlighter(const TextStyle());
    expect(() => highlighter.format('just some plain text'), returnsNormally);
  });
}
