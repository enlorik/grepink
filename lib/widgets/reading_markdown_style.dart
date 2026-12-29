import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

/// Sizes a column to its content, like [IntrinsicColumnWidth], but as a
/// distinct type so `flutter_markdown`'s table builder doesn't recognize it
/// and wrap the table in an unbounded horizontal scroll view. Returning a
/// flex factor lets [Table]'s own layout shrink or grow the column
/// proportionally to fit whatever width is actually available, instead of
/// the table always claiming its full natural width.
class _FlexibleIntrinsicColumnWidth extends TableColumnWidth {
  const _FlexibleIntrinsicColumnWidth();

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
  double flex(Iterable<RenderBox> cells) => 1;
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
    // Plain FlexColumnWidth squeezes every column to an equal share of the
    // width, wrapping long content into cramped, uneven rows. Plain
    // IntrinsicColumnWidth keeps columns proportional to their content, but
    // flutter_markdown special-cases that type and wraps the table in an
    // unbounded horizontal scroll view, so a normal 3-4 column table ends up
    // mostly off-screen in a narrow pane. This sizes columns the same way
    // IntrinsicColumnWidth does, but as a type flutter_markdown doesn't
    // recognize, so the table keeps its bounded width and Table's own flex
    // layout shrinks the columns (proportionally to their content) to fit.
    tableColumnWidth: const _FlexibleIntrinsicColumnWidth(),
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
