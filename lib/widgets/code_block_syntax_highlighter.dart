import 'package:flutter/material.dart';
import 'package:flutter_highlight/themes/github.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:highlight/highlight.dart' show Node, highlight;

/// The ```language info string of each *opening* fence in [markdown], in
/// document order, or null for a fence with no language given. flutter_
/// markdown's `SyntaxHighlighter.format(String)` hook only ever receives
/// the code text itself, with no access to the element/language - this
/// recovers the hint by scanning the raw source directly, mirroring the
/// same fence-tracking convention already used in note_source_document.dart.
List<String?> fencedCodeLanguages(String markdown) {
  final languages = <String?>[];
  String? openFence;
  for (final line in markdown.split('\n')) {
    final match = RegExp(r'^\s{0,3}(`{3,}|~{3,})(\S*)').firstMatch(line);
    if (match == null) continue;
    final fenceChar = match.group(1)![0];
    if (openFence == null) {
      openFence = fenceChar;
      final info = match.group(2) ?? '';
      languages.add(info.isEmpty ? null : info);
    } else if (openFence == fenceChar) {
      openFence = null;
    }
  }
  return languages;
}

/// Colors fenced code blocks by token (keyword, string, comment, ...),
/// using each block's own ```language info string when the source gave one
/// - GitHub-style accurate highlighting - and falling back to best-effort
/// auto-detection only for fences with no language hint. Blocks are matched
/// to their language in document order via [fencedCodeLanguages], since
/// flutter_markdown's `format` hook only ever sees the code text.
class CodeBlockSyntaxHighlighter implements SyntaxHighlighter {
  CodeBlockSyntaxHighlighter(this.baseStyle, this.languages);

  final TextStyle baseStyle;
  final List<String?> languages;
  int _index = 0;

  // githubTheme ships its own background/text color for a standalone
  // widget; here the surrounding codeblockDecoration already paints the
  // background, so only the token colors are kept.
  static final Map<String, TextStyle> _tokenTheme = {
    for (final entry in githubTheme.entries)
      if (entry.key != 'root') entry.key: entry.value,
  };

  @override
  TextSpan format(String source) {
    final language = _index < languages.length ? languages[_index] : null;
    _index++;
    return TextSpan(
      style: baseStyle,
      children: _spans(
        highlight
            .parse(source, language: language, autoDetection: language == null)
            .nodes ??
            const [],
      ),
    );
  }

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
