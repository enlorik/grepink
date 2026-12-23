import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/github.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:highlight/highlight.dart' show Node, highlight;

/// Colors fenced code blocks by token (keyword, string, comment, ...) using
/// best-effort language auto-detection, via flutter_markdown's dedicated
/// `pre`-block formatting hook. Inline `code` spans don't go through this
/// hook, so they keep their plain monospace styling untouched.
class CodeBlockSyntaxHighlighter implements SyntaxHighlighter {
  CodeBlockSyntaxHighlighter(this.baseStyle);

  final TextStyle baseStyle;

  // githubTheme ships its own background/text color for a standalone
  // widget; here the surrounding codeblockDecoration already paints the
  // background, so only the token colors are kept.
  static final Map<String, TextStyle> _tokenTheme = {
    for (final entry in githubTheme.entries)
      if (entry.key != 'root') entry.key: entry.value,
  };

  @override
  TextSpan format(String source) => TextSpan(
    style: baseStyle,
    children: _spans(highlight.parse(source, autoDetection: true).nodes ?? const []),
  );

  List<TextSpan> _spans(List<Node> nodes) => [
    for (final node in nodes)
      if (node.value != null)
        TextSpan(
          text: node.value,
          style: node.className == null ? null : _tokenTheme[node.className],
        )
      else if (node.children != null)
        TextSpan(
          style: node.className == null ? null : _tokenTheme[node.className],
          children: _spans(node.children!),
        ),
  ];
}
