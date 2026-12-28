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

  // A token that can't appear in real note text and won't match any of
  // visibleMarkdown's own regexes, used to carve fenced blocks out as
  // opaque placeholder lines before any display-only transform runs.
  static const _fenceToken = 'grepinkFence';

  /// Replaces every fenced code block in [source] with an opaque, single-line
  /// placeholder, returning the rewritten text plus the exact original text
  /// of each fence (including its markers) in document order. Restoring them
  /// with [_restoreFences] guarantees nothing between here and there -
  /// whatever it is, today or added later - can ever reach inside a fence by
  /// accident, instead of relying on every single pass remembering to track
  /// fence state itself (a link-detection pass already forgot to once).
  static (String, List<String>) _extractFences(String source) {
    final fences = <String>[];
    final out = <String>[];
    String? openFence;
    var buffer = StringBuffer();
    for (final line in source.split('\n')) {
      final marker = RegExp(r'^\s{0,3}(`{3,}|~{3,})').firstMatch(line);
      if (openFence == null) {
        if (marker != null) {
          openFence = marker[1]![0];
          buffer = StringBuffer()..writeln(line);
        } else {
          out.add(line);
        }
        continue;
      }
      buffer.writeln(line);
      if (marker != null && marker[1]![0] == openFence) {
        fences.add(buffer.toString().trimRight());
        out.add('$_fenceToken${fences.length - 1}');
        openFence = null;
      }
    }
    if (openFence != null) {
      // An unterminated fence - keep whatever was collected rather than
      // silently dropping it or leaving it unprotected.
      fences.add(buffer.toString().trimRight());
      out.add('$_fenceToken${fences.length - 1}');
    }
    return (out.join('\n'), fences);
  }

  static String _restoreFences(String source, List<String> fences) {
    var result = source;
    for (var i = 0; i < fences.length; i++) {
      result = result.replaceFirst('$_fenceToken$i', fences[i]);
    }
    return result;
  }

  static String visibleMarkdown(String content) {
    final extracted = _extractFences(
      normalizeMarkdownLists(content.replaceAll(_metadata, '').trim()),
    );
    final withoutFences = extracted.$1;
    final fences = extracted.$2;
    // Legacy drafts wrapped provider list markers in another bullet. This is
    // display-only and deliberately leaves thematic breaks intact.
    final clean = withoutFences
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
    return _restoreFences(linked, fences);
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
