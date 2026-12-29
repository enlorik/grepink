import 'dart:convert';

import 'markdown_list_lines.dart';

import '../models/grounded_answer.dart';

/// Portable source excerpts travel with the note through sync and export.
/// Only citations used by the saved draft are embedded; no provider response
/// or credentials are retained. The comment stays invisible in Markdown.
class NoteSourceDocument {
  static final _metadata = RegExp(
    r'<!-- grepink-sources:([A-Za-z0-9+/=]+) -->',
  );

  static String identity(GroundedAnswerCitation c) =>
      jsonEncode([c.url, c.passage, c.snippet]);

  static String passageKey(String text) => text
      .replaceAll(RegExp(r'\[Source(?: \d+)?\]\((?:<[^>]+>|[^)]+)\)'), '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!)
      .replaceFirst(RegExp(r'^\s*(?:[-+*•]|\d+[.)])\s+'), '')
      .replaceAllMapped(
        RegExp(r'\*\*(.*?)\*\*|__(.*?)__|`([^`]+)`'),
        (m) => m[1] ?? m[2] ?? m[3]!,
      )
      .replaceFirst(RegExp(r'^\s*#{1,6}\s+'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();

  static List<GroundedAnswerCitation> forPassage(
    String content,
    String passage,
    List<String> urls,
  ) {
    final all = sources(content);
    return [
      for (final url in urls)
        ...(() {
          final matching = all
              .where(
                (c) =>
                    c.url == url &&
                    c.passage != null &&
                    passageKey(c.passage!) == passageKey(passage),
              )
              .toList();
          if (matching.isNotEmpty) return matching;
          // Old notes have no per-claim association. Preserve their source link but
          // let the reader locate text instead of recycling another claim's quote.
          final legacy = all
              .where((c) => c.url == url && c.passage == null)
              .toList();
          if (legacy.isNotEmpty) {
            return legacy
                .map(
                  (c) => GroundedAnswerCitation(
                    id: c.id,
                    title: c.title,
                    url: c.url,
                  ),
                )
                .toList();
          }
          return [
            GroundedAnswerCitation(
              id: url,
              title: Uri.tryParse(url)?.host ?? 'Source',
              url: url,
            ),
          ];
        })(),
    ];
  }

  static String encode(Iterable<GroundedAnswerCitation> citations) {
    final rows = citations
        .map(
          (c) => {
            'url': c.url,
            'title': c.title,
            if (c.passage != null) 'passage': c.passage,
            if (c.snippet != null)
              'snippet': c.snippet!.length > 4000
                  ? c.snippet!.substring(0, 4000)
                  : c.snippet,
          },
        )
        .toList();
    if (rows.isEmpty) return '';
    return '<!-- grepink-sources:${base64Encode(utf8.encode(jsonEncode(rows)))} -->';
  }

  static List<GroundedAnswerCitation> sources(String content) {
    final result = <String, GroundedAnswerCitation>{};
    for (final match in _metadata.allMatches(content)) {
      try {
        final rows = jsonDecode(utf8.decode(base64Decode(match[1]!)));
        if (rows is! List) continue;
        for (final row in rows) {
          if (row is! Map || row['url'] is! String) continue;
          final url = row['url'] as String;
          final uri = Uri.tryParse(url);
          if (uri == null || !['http', 'https'].contains(uri.scheme)) continue;
          final citation = GroundedAnswerCitation(
            id: url,
            title: row['title'] is String ? row['title'] as String : uri.host,
            url: url,
            snippet: row['snippet'] is String ? row['snippet'] as String : null,
            passage: row['passage'] is String ? row['passage'] as String : null,
          );
          result[identity(citation)] = citation;
        }
      } catch (_) {
        // A manually edited or old metadata block must never prevent reading.
      }
    }
    return result.values.toList();
  }

  static String withoutMetadata(String content, {bool trim = true}) {
    if (trim) return content.replaceAll(_metadata, '').trim();
    // The writer adds exactly two separator newlines before each metadata block;
    // retain all actual draft whitespace so typing a space cannot close editing.
    return content.replaceAll(
      RegExp(r'(?:\n\n)?<!-- grepink-sources:[A-Za-z0-9+/=]+ -->'),
      '',
    );
  }

  static String visibleMarkdown(String content) {
    // Fenced code blocks must never be seen by the display-only rewrites
    // below, so their content can never be mistaken for note prose no matter
    // what it contains (including lines that look like a different fence
    // type). Pull every fence out into an opaque placeholder up front, run
    // the rewrites on the fence-free text, then put the original fence text
    // back verbatim.
    final fences = _FenceExtraction.extract(
      content.replaceAll(_metadata, '').trim(),
    );
    // Legacy drafts wrapped provider list markers in another bullet.
    // This is display-only and deliberately leaves thematic breaks intact.
    final clean = normalizeMarkdownLists(fences.text)
        .split('\n')
        .map(
          (line) => line.replaceFirstMapped(
            RegExp(r'^(\s*)[-+*]\s+([-+*]\s+)(?=[^\s*+\-])'),
            (m) => '${m[1]}${m[2]}',
          ),
        )
        .join('\n');
    // Older generated drafts split a bold phrase across two list items at a
    // sentence boundary. Join that narrowly identified display fragment while
    // retaining both source links and leaving stored/exported Markdown alone.
    final lines = clean.split('\n');
    final repairedLines = <String>[];
    final fragments = RegExp(
      r'^(\s*[-+*]\s+\*\*[^\n*]*?\[Source(?: \d+)?\]\([^\n]+\))\n[-+*]\s+([^\n]*?\*\*[^\n]*)$',
    );
    for (var i = 0; i < lines.length; i++) {
      final match = i + 1 < lines.length
          ? fragments.firstMatch('${lines[i]}\n${lines[i + 1]}')
          : null;
      if (match != null) {
        repairedLines.add('${match[1]} ${match[2]}');
        i++;
      } else {
        repairedLines.add(lines[i]);
      }
    }
    final repaired = repairedLines.join('\n');
    // Existing drafts used a plain source directory; render compact links
    // without rewriting the saved note or losing its original URLs.
    final directoryLink = RegExp(r'^- (.+) — (https?://\S+)\s*$');
    final linked = repaired
        .split('\n')
        .map(
          (line) => line.replaceFirstMapped(
            directoryLink,
            (m) =>
                '- [${m[1]!.replaceAll('[', '').replaceAll(']', '')}](<${m[2]}>)',
          ),
        )
        .join('\n');
    return fences.restore(linked);
  }

  /// Strips markdown syntax markers (citation suffixes, links, list/heading
  /// prefixes, emphasis) down to plain readable prose, for display contexts
  /// that don't render markdown (eg. a compact card preview).
  static String plainText(String markdown) => markdown
      .replaceAll(RegExp(r'\s*\[Source(?: \d+)?\]\((?:<[^>]+>|[^)]+)\)'), '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!)
      .replaceFirst(RegExp(r'^\s*(?:[-+*•]|\d+[.)]|#{1,6})\s+'), '')
      .replaceAllMapped(
        RegExp(r'\*\*(.*?)\*\*|__(.*?)__|`([^`]+)`'),
        (m) => m[1] ?? m[2] ?? m[3]!,
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Splits note content into an optional leading heading (eg. the
  /// auto-generated "New knowledge" section label) and the remaining body,
  /// both markdown-stripped - so a compact preview can style the heading as
  /// a small aesthetic label instead of showing raw "## New knowledge" text.
  static NotePreview preview(String content) {
    final visible = visibleMarkdown(content);
    final lines = visible.split('\n');
    var i = 0;
    while (i < lines.length && lines[i].trim().isEmpty) {
      i++;
    }
    final headingMatch = i < lines.length
        ? RegExp(r'^(#{1,6})\s+(.+)$').firstMatch(lines[i].trim())
        : null;
    if (headingMatch == null) {
      return NotePreview(body: plainText(visible));
    }
    final heading = plainText(headingMatch.group(2)!);
    final rest = lines.skip(i + 1).join('\n');
    return NotePreview(heading: heading, body: plainText(rest));
  }
}

/// Pulls every fenced code block out of a document into an opaque
/// placeholder so later display-only text rewrites can never see (and
/// therefore never corrupt) fence content, then restores the original fence
/// text verbatim once those rewrites are done. Open/close fences are matched
/// by marker character (backtick vs tilde), the same rule Markdown itself
/// uses, so a tilde-fence-shaped line inside a backtick-fenced block's own
/// content can't be mistaken for the block's closing fence. An unterminated
/// trailing fence is kept rather than dropped.
class _FenceExtraction {
  final String text;
  final List<String> _blocks;
  const _FenceExtraction._(this.text, this._blocks);

  static final _fenceMarker = RegExp(r'^\s{0,3}(`{3,}|~{3,})');

  static _FenceExtraction extract(String content) {
    final output = <String>[];
    final blocks = <String>[];
    String? openMarker;
    List<String>? current;
    for (final line in content.split('\n')) {
      final marker = _fenceMarker.firstMatch(line);
      if (openMarker == null) {
        if (marker != null) {
          openMarker = marker[1]![0];
          current = [line];
        } else {
          output.add(line);
        }
        continue;
      }
      current!.add(line);
      if (marker != null && marker[1]![0] == openMarker) {
        blocks.add(current.join('\n'));
        output.add(_placeholder(blocks.length - 1));
        openMarker = null;
        current = null;
      }
    }
    if (current != null) {
      blocks.add(current.join('\n'));
      output.add(_placeholder(blocks.length - 1));
    }
    return _FenceExtraction._(output.join('\n'), blocks);
  }

  // Private-use-area characters can't appear in ordinary note text and
  // don't match any character class used by this file's other regexes, so
  // this token can never collide with real content or get rewritten itself.
  static String _placeholder(int index) => '\uE000$index\uE000';

  String restore(String rewritten) {
    var result = rewritten;
    for (var i = 0; i < _blocks.length; i++) {
      result = result.replaceAll(_placeholder(i), _blocks[i]);
    }
    return result;
  }
}

/// A compact, display-only split of note content for preview surfaces.
class NotePreview {
  final String? heading;
  final String body;
  const NotePreview({this.heading, required this.body});
}

/// A target is an exact offset in a particular editor snapshot, never a global
/// replace of heading text (which can legitimately repeat).
class NoteInsertionTarget {
  final String label;
  final int offset;
  const NoteInsertionTarget(this.label, this.offset);
}

List<NoteInsertionTarget> noteInsertionTargets(String content) {
  final result = <NoteInsertionTarget>[];
  var offset = 0;
  var fenced = false;
  String? fence;
  for (final line in content.split('\n')) {
    final marker = RegExp(r'^\s{0,3}(`{3,}|~{3,})').firstMatch(line);
    if (marker != null) {
      final current = marker[1]![0];
      if (!fenced) {
        fenced = true;
        fence = current;
      } else if (fence == current) {
        fenced = false;
      }
    } else if (!fenced && RegExp(r'^#{1,6}\s+').hasMatch(line)) {
      if (result.isNotEmpty) {
        final previous = result.removeLast();
        result.add(NoteInsertionTarget(previous.label, offset));
      }
      result.add(
        NoteInsertionTarget(
          line.replaceFirst(RegExp(r'^#+\s+'), ''),
          content.length,
        ),
      );
    }
    offset += line.length + 1;
  }
  return [const NoteInsertionTarget('End of note', -1), ...result];
}

/// The result of splicing a draft into a note, plus the exact character
/// range the draft landed at so callers can call out what just changed.
class NoteInsertionResult {
  final String content;
  final int start;
  final int end;
  const NoteInsertionResult(this.content, this.start, this.end);
}

NoteInsertionResult insertNoteDraftRange(
  String content,
  String draft,
  int offset,
) {
  final at = offset < 0 ? content.length : offset.clamp(0, content.length);
  final before = content.substring(0, at).trimRight();
  final body = draft.trim();
  final after = content.substring(at).trimLeft();
  final joined = [
    before,
    body,
    after,
  ].where((s) => s.isNotEmpty).join('\n\n');
  final start = before.isEmpty ? 0 : before.length + 2;
  return NoteInsertionResult(joined, start, start + body.length);
}

String insertNoteDraft(String content, String draft, int offset) =>
    insertNoteDraftRange(content, draft, offset).content;
