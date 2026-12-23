import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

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
    // Flex-dividing columns to fit the pane squeezes every cell to an equal
    // share of the width, wrapping long content into cramped, uneven rows -
    // nothing like how the source page actually laid the table out.
    // Intrinsic widths let columns size to their content instead, and (per
    // flutter_markdown) that also switches the table into a horizontally
    // scrollable container instead of forcing it to fit.
    tableColumnWidth: const IntrinsicColumnWidth(),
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
