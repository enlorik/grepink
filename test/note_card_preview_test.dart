import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/models/note.dart';
import 'package:grepink/theme/app_text_styles.dart';
import 'package:grepink/widgets/note_card.dart';

Note _note(String content) => Note(
      id: '1',
      title: 'A note',
      content: content,
      tags: const [],
      keywords: const [],
      isPinned: false,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      embeddingPending: false,
    );

void main() {
  testWidgets(
      'a leading "## New knowledge" heading renders as a styled label, never as literal hashes',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoteCard(
            note: _note(
              '## New knowledge\n\nCore types include int, float, str, bool.',
            ),
            index: 0,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // No literal markdown syntax should ever reach the screen.
    expect(find.textContaining('##'), findsNothing);

    final heading = tester.widget<Text>(find.text('New knowledge'));
    expect(heading.style?.fontWeight, AppTextStyles.excerptSource.fontWeight);
    expect(
      find.text('Core types include int, float, str, bool.'),
      findsOneWidget,
    );
  });

  testWidgets('a plain-prose note still renders as a single preview line',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NoteCard(note: _note('Just a plain note body.'), index: 0),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Just a plain note body.'), findsOneWidget);
  });
}
