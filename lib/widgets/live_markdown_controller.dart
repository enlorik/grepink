import 'package:flutter/material.dart';

/// A [TextEditingController] that renders inline markdown (bold, italic,
/// inline code, links) styled as you type, instead of showing the raw
/// `**`/`[]()` source. Syntax markers are shrunk to near-invisible while the
/// cursor is away from them, and expand back to full size the moment the
/// selection touches that span, so you can still see and edit them.
///
/// This edits the exact same markdown string the reading view renders -
/// nothing about storage, search, or export changes. Only how the live
/// edit box paints that string changes.
class LiveMarkdownController extends TextEditingController {
  LiveMarkdownController({super.text});

  static final RegExp _token = RegExp(
    r'\*\*(?<bold>[^\n*]+?)\*\*'
    r'|__(?<bold2>[^\n_]+?)__'
    r'|`(?<code>[^`\n]+?)`'
    r'|\[(?<linkLabel>[^\]\n]+)\]\((?<linkUrl>[^)\n]+)\)'
    r'|(?<!\*)\*(?!\*)(?<italic>[^\n*]+?)(?<!\*)\*(?!\*)'
    r'|(?<!_)_(?!_)(?<italic2>[^\n_]+?)(?<!_)_(?!_)',
  );

  static final RegExp _heading = RegExp(r'^(#{1,6})(\s+)');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = (style ?? const TextStyle()).copyWith(height: 1.45);
    final text = this.text;
    final sel = selection;

    bool revealNear(int start, int end) =>
        sel.start <= end && sel.end >= start;

    // Shrink markers rather than zero them out: an extreme size ratio (eg.
    // 0.01px) confuses Flutter's line-breaking and can clip/misplace the
    // text that follows. A modest shrink keeps layout stable while still
    // reading as de-emphasized syntax rather than prose.
    TextStyle hiddenOrShown(TextStyle shown, bool reveal) => reveal
        ? shown
        : shown.copyWith(
            fontSize: (shown.fontSize ?? 14) * .55,
            color: shown.color?.withValues(
              alpha: (shown.color!.a) * .6,
            ),
          );

    final headingMatch = _heading.firstMatch(text);
    TextStyle lineBase = base;
    var bodyStart = 0;
    final spans = <InlineSpan>[];
    if (headingMatch != null) {
      final level = headingMatch.group(1)!.length;
      final size = switch (level) {
        1 => 26.0,
        2 => 22.0,
        3 => 19.0,
        _ => 18.0,
      };
      lineBase = base.copyWith(
        fontSize: size,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: -.3,
      );
      final markerEnd = headingMatch.end;
      final reveal = revealNear(0, markerEnd);
      spans.add(
        TextSpan(
          text: text.substring(0, markerEnd),
          style: hiddenOrShown(
            lineBase.copyWith(color: base.color?.withValues(alpha: .45)),
            reveal,
          ),
        ),
      );
      bodyStart = markerEnd;
    }

    void addPlain(String s) {
      if (s.isEmpty) return;
      spans.add(TextSpan(text: s, style: lineBase));
    }

    final dim = lineBase.copyWith(color: lineBase.color?.withValues(alpha: .4));
    var cursor = bodyStart;
    for (final m in _token.allMatches(text, bodyStart)) {
      if (m.start < cursor) continue;
      addPlain(text.substring(cursor, m.start));
      final reveal = revealNear(m.start, m.end);

      final bold = m.namedGroup('bold') ?? m.namedGroup('bold2');
      final boldMarker = m.namedGroup('bold') != null ? '**' : '__';
      final italic = m.namedGroup('italic') ?? m.namedGroup('italic2');
      final italicMarker = m.namedGroup('italic') != null ? '*' : '_';
      final code = m.namedGroup('code');
      final linkLabel = m.namedGroup('linkLabel');
      final linkUrl = m.namedGroup('linkUrl');

      if (bold != null) {
        spans.add(TextSpan(text: boldMarker, style: hiddenOrShown(dim, reveal)));
        spans.add(
          TextSpan(text: bold, style: lineBase.copyWith(fontWeight: FontWeight.w600)),
        );
        spans.add(TextSpan(text: boldMarker, style: hiddenOrShown(dim, reveal)));
      } else if (italic != null) {
        spans.add(TextSpan(text: italicMarker, style: hiddenOrShown(dim, reveal)));
        spans.add(
          TextSpan(text: italic, style: lineBase.copyWith(fontStyle: FontStyle.italic)),
        );
        spans.add(TextSpan(text: italicMarker, style: hiddenOrShown(dim, reveal)));
      } else if (code != null) {
        spans.add(TextSpan(text: '`', style: hiddenOrShown(dim, reveal)));
        spans.add(
          TextSpan(
            text: code,
            style: lineBase.copyWith(
              fontFamily: 'monospace',
              backgroundColor: lineBase.color?.withValues(alpha: .08),
            ),
          ),
        );
        spans.add(TextSpan(text: '`', style: hiddenOrShown(dim, reveal)));
      } else if (linkLabel != null) {
        spans.add(TextSpan(text: '[', style: hiddenOrShown(dim, reveal)));
        spans.add(
          TextSpan(
            text: linkLabel,
            style: lineBase.copyWith(
              color: const Color(0xFF9E3E69),
              decoration: TextDecoration.underline,
              decorationColor: const Color(0xFF9E3E69).withValues(alpha: .5),
            ),
          ),
        );
        spans.add(
          TextSpan(
            text: ']($linkUrl)',
            style: hiddenOrShown(
              dim.copyWith(fontFamily: 'monospace', fontSize: 14),
              reveal,
            ),
          ),
        );
      }
      cursor = m.end;
    }
    addPlain(text.substring(cursor));

    return TextSpan(style: lineBase, children: spans);
  }
}
