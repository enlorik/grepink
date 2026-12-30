import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/models/note.dart';
import 'package:grepink/providers/notes_provider.dart';
import 'package:grepink/screens/note_editor_screen.dart';

final _note = Note(
  id: 'one',
  title: 'A note',
  content: 'Some content.',
  tags: const [],
  keywords: const [],
  isPinned: false,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  embeddingPending: false,
);

class _MemoryNotes extends NotesNotifier {
  _MemoryNotes(super.ref);
  @override
  Future<void> loadNotes() async {
    state = AsyncValue.data([_note]);
  }
}

void main() {
  Future<Size> titleFieldWidthAt(WidgetTester tester, Size windowSize) async {
    final container = ProviderContainer(
      overrides: [notesProvider.overrideWith((ref) => _MemoryNotes(ref))],
    );
    addTearDown(container.dispose);
    await tester.binding.setSurfaceSize(windowSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: NoteEditorScreen(noteId: 'one', embedded: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final box = find.ancestor(
      of: find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Title',
      ),
      matching: find.byType(ConstrainedBox),
    );
    expect(box, findsOneWidget);
    return tester.getSize(box);
  }

  testWidgets('title field widens past the old 720 cap on a normal desktop window',
      (tester) async {
    final size = await titleFieldWidthAt(tester, const Size(1300, 900));
    expect(size.width, greaterThan(720));
  });

  testWidgets(
      'title field stays aligned with the note body cap on a very wide window',
      (tester) async {
    final size = await titleFieldWidthAt(tester, const Size(1800, 900));
    expect(size.width, lessThan(1000));
    expect(size.width, greaterThan(720));
  });
}
