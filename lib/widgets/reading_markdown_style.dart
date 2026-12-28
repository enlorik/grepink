import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

/// Sizes a column to its content, like [IntrinsicColumnWidth], but as a
/// distinct type so flutter_markdown's table builder doesn't recognize it
/// and wrap the table in its own always-scrollable, unbounded-width
/// container (it specifically checks `is IntrinsicColumnWidth`). Carrying
/// a flex factor instead lets Flutter's own Table layout shrink columns
/// proportionally - wrapping their text - to fit whatever bounded width
/// the table actually has, only falling back to the table's own
/// horizontal scrollbar for content that genuinely can't shrink further
/// (eg. a single unbreakable long token).
class _ReadableColumnWidth extends TableColumnWidth {
  const _ReadableColumnWidth();

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) {
    var result = 0.0;
    for (final cell in cells) {
      result = math.max(result, cell.getMinIntrinsicWidth(double.infinity));
    }
    return result;
  }

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) {
    var result = 0.0;
    for (final cell in cells) {
      result = math.max(result, cell.getMaxIntrinsicWidth(double.infinity));
    }
    return result;
  }

  @override
  double? flex(Iterable<RenderBox> cells) => 1;
}

/// One restrained type scale for notes and extracted article text.
MarkdownStyleSheet readingMarkdownStyle(
  BuildContext context, {
  bool compact = false,
}) {
  final theme = Theme.of(context);
  final body = theme.textTheme.bodyLarge!.copyWith(
    fontSize: compact ? 16 : 17,
    height: 1.45,
    letterSpacing: 0,
    color: theme.colorScheme.onSurface,
  );
  TextStyle heading(double size) => body.copyWith(
    fontSize: size,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -.3,
  );
  return MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: body,
    h1: heading(compact ? 20 : 26),
    h2: heading(compact ? 18 : 22),
    h3: heading(compact ? 17 : 19),
    h4: heading(18),
    h5: heading(17),
    h6: heading(16),
    strong: const TextStyle(fontWeight: FontWeight.w600),
    blockSpacing: 8,
    listBullet: body,
    listIndent: 22,
    code: body.copyWith(fontFamily: 'monospace', fontSize: compact ? 14 : 16),
    codeblockPadding: const EdgeInsets.all(12),
    codeblockDecoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(8),
    ),
    // Plain IntrinsicColumnWidth sizes every column to its full natural
    // content width with no limit, and flutter_markdown wraps that in a
    // horizontally scrollable container instead of ever shrinking it - so
    // a normal 2-4 column table ends up needing a sideways scroll just to
    // read the last column, rather than actually fitting the pane. Using
    // flex keeps columns proportional to their content (unlike plain
    // FlexColumnWidth's equal split) while still letting Flutter's own
    // Table layout shrink them - wrapping their text - to fit the width
    // that's actually available.
    tableColumnWidth: const _ReadableColumnWidth(),
    tableScrollbarThumbVisibility: true,
    blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    blockquoteDecoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          color: theme.colorScheme.primary.withValues(alpha: .35),
          width: 2,
        ),
      ),
    ),
  );
}
