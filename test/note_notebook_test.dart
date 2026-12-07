import 'dart:async';
import 'package:grepink/models/evidence_item.dart';
import 'package:grepink/models/grounded_answer_provider_outcome.dart';
import 'package:grepink/services/grounded_answer_provider.dart';
import 'package:grepink/services/local_evidence_retriever.dart';
import 'package:grepink/providers/claim_review_provider.dart';
import 'package:grepink/providers/knowledge_ingestion_provider.dart';
import 'dart:io';
import 'package:flutter/gestures.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grepink/models/grounded_answer.dart';
import 'package:grepink/models/note.dart';
import 'package:grepink/theme/app_text_styles.dart';
import 'package:grepink/theme/app_colors.dart';
import 'package:grepink/providers/notes_provider.dart';
import 'package:grepink/screens/notes_list_screen.dart';
import 'package:grepink/screens/note_editor_screen.dart';
import 'package:grepink/services/note_source_document.dart';
import 'package:grepink/widgets/note_reading_view.dart';

final _notes = [
  Note(
    id: 'one',
    title: 'Rust notebook',
    content:
        '# Types\n\n**Scalar** values represent one piece of information, such as a number or a boolean. [Source](https://example.com/types)\n\n## Compound values\n\nRust combines values without hiding how they are stored. A **tuple** can hold different types; an **array** contains values of the same type.\n\n- **Tuples** have a fixed number of elements.\n- **Arrays** have a known length and one element type.\n\n## Sized and unsized\n\n**Sized vs. Unsized:** a sized type has a size the compiler knows; slices describe a sequence whose length can vary.\n\n> Read the idea first, inspect its source, then add the missing piece to your note.\n\n${NoteSourceDocument.encode([const GroundedAnswerCitation(id: '1', title: 'Rust reference', url: 'https://example.com/types', snippet: '**Saved** explanation.', passage: '**Scalar** values represent one piece of information, such as a number or a boolean.')])}',
    tags: const [],
    keywords: const [],
    isPinned: false,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
    embeddingPending: false,
  ),
  Note(
    id: 'two',
    title: 'Second note',
    content: 'Other knowledge',
    tags: const [],
    keywords: const [],
    isPinned: false,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
    embeddingPending: false,
  ),
];

/// Returns local evidence whose content matches [content], so the real
/// [TextSimilarityClaimDeduplicationService] classifies the next answer
/// as already known regardless of which note is open.
class _MatchingLocalEvidence implements LocalEvidenceRetriever {
  final String content;
  final String? sourceUrl;
  _MatchingLocalEvidence(this.content, {this.sourceUrl});
  @override
  Future<List<EvidenceItem>> retrieve(String question) async => [
    EvidenceItem(
      id: 'local_match',
      type: EvidenceType.localNote,
      title: 'Existing note',
      content: content,
      sourceUrl: sourceUrl,
    ),
  ];
}

class _MemoryNotes extends NotesNotifier {
  _MemoryNotes(super.ref);
  @override
  Future<void> loadNotes() async {
    state = AsyncValue.data(_notes);
  }

  @override
  Future<void> updateNote(Note note) async {
    state = AsyncValue.data([note, _notes.last]);
  }
}

class _Answers implements GroundedAnswerProvider {
  final requests = <String>[];
  Completer<GroundedAnswerProviderOutcome>? pending;
  @override
  Future<GroundedAnswerProviderOutcome> fetchGroundedAnswer(
    String question,
  ) async {
    requests.add(question);
    if (pending != null) return pending!.future;
    return GroundedAnswerSuccess(
      GroundedAnswer(
        question: question,
        answerText: '## Tuples\n\nA tuple keeps the order of its fields.',
        citations: const [
          GroundedAnswerCitation(
            id: 'layout',
            title: 'Tuple layout',
            url: 'https://example.com/layout',
            snippet: 'Fields retain their declared order.',
            passage: 'A tuple keeps the order of its fields.',
            startIndex: 11,
            endIndex: 48,
          ),
        ],
        providerName: 'Test',
        generatedAt: DateTime(2026),
      ),
    );
  }
}

void main() {
  testWidgets(
    'inline answers continue, start fresh, and retain history when hidden',
    (tester) async {
      final answers = _Answers();
      final container = ProviderContainer(
        overrides: [
          notesProvider.overrideWith((ref) => _MemoryNotes(ref)),
          groundedAnswerProviderProvider.overrideWith((ref) async => answers),
        ],
      );
      addTearDown(container.dispose);
      await tester.binding.setSurfaceSize(const Size(1400, 1000));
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
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('ask-question-field'));
      await tester.enterText(field, 'What is a tuple?');
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pumpAndSettle();
      expect(answers.requests.single, 'What is a tuple?');
      expect(find.byType(NoteReadingView), findsOneWidget);
      expect(
        container.read(notesProvider).value!.first.content,
        isNot(contains('A tuple keeps')),
      );
      await tester.tap(find.text('Hide question'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      await tester.enterText(field, 'What about arrays?');
      final send = find.byKey(const Key('ask-note-button'));
      expect(send.hitTestable(), findsOneWidget);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(
        answers.requests.last,
        contains('Previous question: What is a tuple?'),
      );
      expect(
        answers.requests.last,
        contains('Current question: What about arrays?'),
      );
      expect(answers.requests.last, isNot(contains('**Scalar**')));
      await tester.tap(find.byKey(const Key('note-question-mode')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New question').last);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'Explain Kotlin');
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pumpAndSettle();
      expect(answers.requests.last, 'Explain Kotlin');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pending answer preserves concurrent edits and cannot leak into another note',
    (tester) async {
      final answers = _Answers()
        ..pending = Completer<GroundedAnswerProviderOutcome>();
      final container = ProviderContainer(
        overrides: [
          notesProvider.overrideWith((ref) => _MemoryNotes(ref)),
          groundedAnswerProviderProvider.overrideWith((ref) async => answers),
        ],
      );
      addTearDown(container.dispose);
      await tester.binding.setSurfaceSize(const Size(1400, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Future<void> open(String id) async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: NoteEditorScreen(noteId: id, embedded: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      GroundedAnswerSuccess reply() => GroundedAnswerSuccess(
        GroundedAnswer(
          question: 'q',
          answerText: 'A new answer.',
          citations: [],
          providerName: 'Test',
          generatedAt: DateTime(2026),
        ),
      );
      await open('one');
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('ask-question-field')),
        'Question one',
      );
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('ask-note-button')));
      expect(answers.requests, hasLength(1));
      final reader = tester.widget<NoteReadingView>(
        find.byType(NoteReadingView),
      );
      reader.onChanged!('${reader.content}\n\nMy concurrent edit.');
      await tester.pump();
      answers.pending!.complete(reply());
      await tester.pumpAndSettle();
      final updated = tester
          .widget<NoteReadingView>(find.byType(NoteReadingView))
          .content;
      expect(updated, contains('My concurrent edit.'));
      expect(updated, contains('A new answer.'));
      answers.pending = Completer<GroundedAnswerProviderOutcome>();
      await tester.enterText(
        find.byKey(const Key('ask-question-field')),
        'Question two',
      );
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pump();
      // A loading spinner must not be settled while intentionally holding the reply.
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: NoteEditorScreen(noteId: 'two', embedded: true),
          ),
        ),
      );
      await tester.pump();
      answers.pending!.complete(reply());
      await tester.pumpAndSettle();
      final second = tester
          .widget<NoteReadingView>(find.byType(NoteReadingView))
          .content;
      expect(second, contains('Other knowledge'));
      expect(second, isNot(contains('A new answer.')));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed inline request keeps question and note untouched', (
    tester,
  ) async {
    final answers = _Answers()
      ..pending = Completer<GroundedAnswerProviderOutcome>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notesProvider.overrideWith((ref) => _MemoryNotes(ref)),
          groundedAnswerProviderProvider.overrideWith((ref) async => answers),
        ],
        child: const MaterialApp(
          home: NoteEditorScreen(noteId: 'one', embedded: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('ask-question-field'));
    await tester.enterText(field, 'Keep my question');
    await tester.tap(find.byKey(const Key('ask-note-button')));
    await tester.pump();
    answers.pending!.complete(const GroundedAnswerUnauthorized());
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field).controller!.text,
      'Keep my question',
    );
    expect(find.textContaining('Brave rejected'), findsOneWidget);
    expect(
      tester.widget<NoteReadingView>(find.byType(NoteReadingView)).content,
      contains('**Scalar**'),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an answer that only restates existing notes is filtered out, not inserted',
    (tester) async {
      final answers = _Answers();
      final container = ProviderContainer(
        overrides: [
          notesProvider.overrideWith((ref) => _MemoryNotes(ref)),
          groundedAnswerProviderProvider.overrideWith((ref) async => answers),
          // The answer's only sentence restates this local evidence, so the
          // novelty filter should classify it alreadyKnown and drop it.
          localEvidenceRetrieverProvider.overrideWith(
            (ref) => _MatchingLocalEvidence(
              '## Tuples\n\nA tuple keeps the order of its fields.',
              sourceUrl: 'https://example.com/layout',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: NoteEditorScreen(noteId: 'two', embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('ask-question-field')),
        'What is a tuple?',
      );
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pumpAndSettle();
      expect(answers.requests.single, 'What is a tuple?');
      expect(
        tester.widget<NoteReadingView>(find.byType(NoteReadingView)).content,
        isNot(contains('A tuple keeps')),
      );
      expect(find.textContaining('Nothing new to add'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a freshly inserted answer is highlighted, then the highlight fades out',
    (tester) async {
      final output = Platform.environment['GREPINK_LAYOUT_PREVIEW'];
      if (output != null) {
        await tester.runAsync(() async {
          final inter = ByteData.sublistView(
            await File(
              Platform.environment['GREPINK_PREVIEW_FONT']!,
            ).readAsBytes(),
          );
          for (final family in {
            'Inter',
            AppTextStyles.displayMedium.fontFamily!,
            AppTextStyles.titleLarge.fontFamily!,
            AppTextStyles.titleMedium.fontFamily!,
            AppTextStyles.bodyLarge.fontFamily!,
            AppTextStyles.bodyMedium.fontFamily!,
            AppTextStyles.bodySmall.fontFamily!,
            AppTextStyles.excerptSource.fontFamily!,
          }) {
            await (FontLoader(family)..addFont(Future.value(inter))).load();
          }
        });
      }
      final capture = GlobalKey();
      final answers = _Answers();
      await tester.pumpWidget(
        RepaintBoundary(
          key: capture,
          child: ProviderScope(
            overrides: [
              notesProvider.overrideWith((ref) => _MemoryNotes(ref)),
              groundedAnswerProviderProvider.overrideWith(
                (ref) async => answers,
              ),
            ],
            child: const MaterialApp(
              home: NoteEditorScreen(noteId: 'two', embedded: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('ask-question-field')),
        'What is a tuple?',
      );
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pump();
      await tester.pump();

      bool highlightedNow() => tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.color)
          .whereType<Color>()
          .any(
            (color) =>
                color.a > 0 &&
                color.r == AppColors.primaryAccent.r &&
                color.g == AppColors.primaryAccent.g &&
                color.b == AppColors.primaryAccent.b,
          );

      expect(
        highlightedNow(),
        isTrue,
        reason: 'inserted passage should glow right after insertion',
      );
      if (output != null) {
        final boundary =
            capture.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        Future<void> capturePreview(String filename) async {
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('${File(output).parent.path}/$filename');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        await capturePreview('insert-highlight-peak.png');
        await tester.pump(const Duration(milliseconds: 700));
        await capturePreview('insert-highlight-mid-fade.png');
      }
      await tester.pump(const Duration(milliseconds: 1500));
      expect(
        highlightedNow(),
        isFalse,
        reason: 'the glow should have fully faded out by now',
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [430.0, 900.0]) {
    testWidgets(
      'research and evidence stay usable at width $width with the keyboard open',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.binding.setSurfaceSize(Size(width, 780));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [notesProvider.overrideWith((ref) => _MemoryNotes(ref))],
            child: const MaterialApp(
              home: NoteEditorScreen(noteId: 'one', embedded: true),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(
          tester.getCenter(find.byKey(const ValueKey('note-passage-1'))),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ask'));
        await tester.pumpAndSettle();
        final field = find.byKey(const Key('ask-question-field'));
        await tester.ensureVisible(field);
        await tester.enterText(field, 'Keep this question while resizing');
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        expect(find.byType(NoteReadingView), findsOneWidget);
        expect(
          tester.widget<TextField>(field).controller!.text,
          'Keep this question while resizing',
        );
        expect(
          find.textContaining('explanation.', findRichText: true),
          findsWidgets,
        );
        expect(
          tester
              .getRect(field)
              .overlaps(
                tester.getRect(find.byKey(const Key('workspace-evidence'))),
              ),
          isFalse,
        );
        final quote = tester.getRect(
          find.textContaining('explanation.', findRichText: true).first,
        );
        final pane = tester.getRect(
          find.byKey(const Key('workspace-evidence')),
        );
        expect(quote.bottom, lessThanOrEqualTo(pane.bottom));
        expect(quote.top, greaterThanOrEqualTo(pane.top));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Add below inserts reviewed prose at the chosen passage without a question heading and waits for Save',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final container = ProviderContainer(
        overrides: [
          notesProvider.overrideWith((ref) => _MemoryNotes(ref)),
          groundedAnswerProviderProvider.overrideWith(
            (ref) async => _Answers(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: NoteEditorScreen(noteId: 'one', embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final target = find.descendant(
        of: find.byKey(const ValueKey('note-passage-1')),
        matching: find.byTooltip('Add information below this passage'),
      );
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(find.textContaining('After selected passage'), findsWidgets);
      await tester.enterText(
        find.byKey(const Key('ask-question-field')),
        'What is tuple layout?',
      );
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pumpAndSettle();
      final reader = tester.widget<NoteReadingView>(
        find.byType(NoteReadingView).first,
      );
      expect(
        reader.content.indexOf('A tuple keeps'),
        greaterThan(reader.content.indexOf('Scalar')),
      );
      expect(
        reader.content.indexOf('A tuple keeps'),
        lessThan(reader.content.indexOf('## Compound values')),
      );
      expect(reader.content, isNot(contains('# Tuple layout')));
      expect(reader.content, isNot(contains('## New knowledge')));
      expect(reader.content, contains('https://example.com/layout'));
      expect(NoteSourceDocument.sources(reader.content).length, 2);
      expect(
        container.read(notesProvider).value!.first.content,
        isNot(contains('A tuple keeps')),
      );
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).value!.first.content,
        contains('A tuple keeps'),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('saved Markdown renders and source survives reopening', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: NoteReadingView(content: _notes.first.content),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('# Types'), findsNothing);
    expect(find.text('Types'), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('note-passage-1'))),
    );
    await tester.pump();
    expect(find.byKey(const Key('saved-note-source-preview')), findsOneWidget);
    expect(find.text('Rust reference'), findsOneWidget);
    expect(
      find.textContaining('explanation.', findRichText: true),
      findsWidgets,
    );
    await tester.tap(find.byTooltip('Close source'));
    await tester.pump();
    expect(find.byKey(const Key('saved-note-source-preview')), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'desktop shows rendered note and protects unsaved edits on selection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [notesProvider.overrideWith((ref) => _MemoryNotes(ref))],
          child: const MaterialApp(home: NotesListScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NoteReadingView), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('note-passage-0')));
      await tester.pump();
      final body = find.byKey(const Key('active-passage-editor'));
      await tester.enterText(body, '# Types\n\nMy unsaved addition ');
      await tester.pump();
      expect(find.byKey(const Key('active-passage-editor')), findsOneWidget);
      expect(
        tester.widget<TextField>(body).controller!.text,
        endsWith('addition '),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('notebook-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second note').last);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Unsaved changes'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('My unsaved addition', findRichText: true),
        findsWidgets,
      );
      await tester.tap(find.byKey(const Key('notebook-switcher')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second note').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(NoteReadingView),
          matching: find.text('Other knowledge'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('reopened appended source metadata is not an unsaved edit', (
    tester,
  ) async {
    final original = _notes.first;
    _notes[0] = original.copyWith(
      content: '${original.content}\n\n${original.content}',
    );
    addTearDown(() => _notes[0] = original);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [notesProvider.overrideWith((ref) => _MemoryNotes(ref))],
        child: const MaterialApp(
          home: NoteEditorScreen(noteId: 'one', embedded: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final state = tester.state<NoteEditorScreenState>(
      find.byType(NoteEditorScreen),
    );
    final leaving = state.confirmLeave();
    await tester.pump();
    expect(find.text('Unsaved changes'), findsNothing);
    expect(await leaving, isTrue);
  });

  testWidgets(
    'research inserts into the unsaved note without leaving the reader',
    (tester) async {
      tester.view.physicalSize = const Size(1520, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final output = Platform.environment['GREPINK_LAYOUT_PREVIEW'];
      if (output != null) {
        await tester.runAsync(() async {
          final inter = ByteData.sublistView(
            await File(
              Platform.environment['GREPINK_PREVIEW_FONT']!,
            ).readAsBytes(),
          );
          for (final family in {
            'Inter',
            AppTextStyles.displayMedium.fontFamily!,
            AppTextStyles.titleLarge.fontFamily!,
            AppTextStyles.titleMedium.fontFamily!,
            AppTextStyles.bodyLarge.fontFamily!,
            AppTextStyles.bodyMedium.fontFamily!,
            AppTextStyles.bodySmall.fontFamily!,
            AppTextStyles.excerptSource.fontFamily!,
          }) {
            await (FontLoader(family)..addFont(Future.value(inter))).load();
          }
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        });
      }
      final capture = GlobalKey();
      final container = ProviderContainer(
        overrides: [
          notesProvider.overrideWith((ref) => _MemoryNotes(ref)),
          groundedAnswerProviderProvider.overrideWith(
            (ref) async => _Answers(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        RepaintBoundary(
          key: capture,
          child: UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                fontFamily: 'Inter',
                scaffoldBackgroundColor: AppColors.backgroundStart,
                dividerTheme: const DividerThemeData(
                  color: AppColors.dividerBorder,
                ),
                colorScheme: const ColorScheme.light(
                  primary: AppColors.primaryAction,
                  primaryContainer: AppColors.primaryAccent,
                  surface: AppColors.surface,
                  onSurface: AppColors.bodyText,
                ),
              ),
              home: const NotesListScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('ask-question-field')),
        'What is a tuple?',
      );
      await tester.tap(find.byKey(const Key('ask-note-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('original-note-document')), findsOneWidget);
      expect(find.byType(NoteReadingView), findsOneWidget);
      if (output != null) {
        Future<void> capturePreview(String filename) async {
          final boundary =
              capture.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File('${File(output).parent.path}/$filename');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        await capturePreview('notebook-workspace.png');
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        final mainReader = find.byType(NoteReadingView).first;
        await tester.ensureVisible(
          find.byKey(const ValueKey('note-passage-1')),
        );
        await tester.pumpAndSettle();
        await mouse.moveTo(
          tester.getCenter(
            find.descendant(
              of: mainReader,
              matching: find.byKey(const ValueKey('note-passage-1')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('workspace-evidence')), findsOneWidget);
        await tester.tap(find.byKey(const Key('ask-question-field')));
        await tester.enterText(
          find.byKey(const Key('ask-question-field')),
          'How are tuples laid out?',
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Saved', findRichText: true), findsWidgets);
        final evidenceRect = tester.getRect(
          find.byKey(const Key('workspace-evidence')),
        );
        final questionRect = tester.getRect(
          find.byKey(const Key('ask-question-field')),
        );
        expect(evidenceRect.overlaps(questionRect), isFalse);
        await capturePreview('notebook-sources-workspace.png');
      }
      final reader = tester.widget<NoteReadingView>(
        find.byType(NoteReadingView).first,
      );
      expect(find.byKey(const Key('research-workspace')), findsNothing);
      expect(find.byKey(const Key('original-note-document')), findsOneWidget);
      expect(reader.content, contains('## Tuples'));
      expect(reader.content, contains('[Source](https://example.com/types)'));
      expect(
        NoteSourceDocument.sources(
          reader.content,
        ).firstWhere((c) => c.url.endsWith('/types')).snippet,
        '**Saved** explanation.',
      );
      expect(
        container.read(notesProvider).value!.first.content,
        isNot(contains('## Tuples')),
      );
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final saved = container.read(notesProvider).value!.first;
      expect(saved.content, contains('## Tuples'));
      expect(
        NoteSourceDocument.sources(
          saved.content,
        ).firstWhere((c) => c.url.endsWith('/types')).snippet,
        '**Saved** explanation.',
      );
      final editor = tester.state<NoteEditorScreenState>(
        find.byType(NoteEditorScreen),
      );
      expect(await editor.confirmLeave(), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
