import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/note.dart';
import 'note_editor_screen.dart';
import '../providers/notes_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/grepink_fab.dart';
import '../widgets/grepink_bottom_nav.dart';
import '../widgets/glass/ambient_background.dart';

class NotesListScreen extends ConsumerStatefulWidget {
  const NotesListScreen({super.key});

  @override
  ConsumerState<NotesListScreen> createState() => _NotesListScreenState();
}

class _NotesListScreenState extends ConsumerState<NotesListScreen> {
  final Map<String, bool> _deletingIds = {};
  final _editorKey = GlobalKey<NoteEditorScreenState>();
  List<Note> _visibleNotes = [];
  String? _selectedId;

  Future<void> _selectNote(String id) async {
    if (_selectedId == id) return;
    if (_editorKey.currentState != null &&
        !await _editorKey.currentState!.confirmLeave()) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _selectedId = id;
    });
  }

  final int _navIndex = 0;

  void _onNavTap(int index) {
    if (index == 0) return;
    if (index == 1) context.push('/search');
    if (index == 2) context.push('/settings');
  }

  Future<void> _deleteNote(String id) async {
    setState(() => _deletingIds[id] = true);
    await Future.delayed(const Duration(milliseconds: 200));
    if (mounted) {
      await ref.read(notesProvider.notifier).deleteNote(id);
      if (mounted) setState(() => _deletingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final notesAsync = ref.watch(notesProvider);
    if (notesAsync.valueOrNull != null) _visibleNotes = notesAsync.valueOrNull!;
    final pinnedNotes = ref.watch(pinnedNotesProvider);
    final unpinnedNotes = ref.watch(unpinnedNotesProvider);

    return Scaffold(
      body: AmbientBackground(
        baseColor: AppColors.backgroundStart,
        colors: [
          AppColors.primaryAccent.withValues(alpha: 0.35),
          AppColors.backgroundEnd.withValues(alpha: 0.55),
          AppColors.keywordHighlight.withValues(alpha: 0.16),
        ],
        child: SafeArea(
          child: Column(
            children: [
              if (_visibleNotes.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Grepink',
                          style: AppTextStyles.displayMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'New note',
                        onPressed: () => context.push('/note/new'),
                        icon: const Icon(
                          Icons.add,
                          color: AppColors.deepAction,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.search,
                          color: AppColors.deepAction,
                        ),
                        onPressed: () => context.push('/search'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: _visibleNotes.isNotEmpty
                    ? _buildNotebook(_visibleNotes)
                    : notesAsync.when(
                        loading: () => const Center(
                          child: CircularProgressIndicator(
                            color: AppColors.primaryAction,
                          ),
                        ),
                        error: (e, _) => Center(
                          child: Text(
                            'Error loading notes',
                            style: AppTextStyles.bodyMedium,
                          ),
                        ),
                        data: (_) {
                          if (pinnedNotes.isEmpty && unpinnedNotes.isEmpty) {
                            return _buildEmptyState();
                          }
                          return _buildNotebook([
                            ...pinnedNotes,
                            ...unpinnedNotes,
                          ]);
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: _visibleNotes.isNotEmpty
          ? null
          : GrepinkFab(onPressed: () => context.push('/note/new')),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: GrepinkBottomNav(
        currentIndex: _navIndex,
        onTap: _onNavTap,
      ),
    );
  }

  Widget _buildNotebook(List<Note> notes) {
    _selectedId ??= notes.first.id;
    final active = notes.where((n) => n.id == _selectedId);
    final selected = active.isEmpty ? notes.first : active.first;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: const Key('notebook-switcher'),
                        value: selected.id,
                        isExpanded: true,
                        menuMaxHeight: 420,
                        borderRadius: BorderRadius.circular(16),
                        items: notes
                            .map(
                              (note) => DropdownMenuItem(
                                value: note.id,
                                child: Text(
                                  note.isPinned
                                      ? '• ${note.title}'
                                      : note.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id != null) _selectNote(id);
                        },
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'New note',
                onPressed: () => context.push('/note/new'),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: 'Search notes',
                onPressed: () => context.push('/search'),
                icon: const Icon(Icons.search),
              ),
              PopupMenuButton<String>(
                tooltip: 'Note actions',
                onSelected: (action) async {
                  if (action == 'pin') {
                    await ref
                        .read(notesProvider.notifier)
                        .togglePin(selected.id);
                    return;
                  }
                  if (action == 'delete' &&
                      context.mounted &&
                      await _showDeleteConfirm(context)) {
                    if (_editorKey.currentState != null &&
                        !await _editorKey.currentState!.confirmLeave()) {
                      return;
                    }
                    if (!mounted) return;
                    await _deleteNote(selected.id);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'pin',
                    child: Text(selected.isPinned ? 'Unpin' : 'Pin'),
                  ),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: NoteEditorScreen(
            key: _editorKey,
            noteId: selected.id,
            embedded: true,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 80,
            height: 80,
            child: Icon(
              Icons.lightbulb_outline,
              size: 80,
              color: AppColors.primaryAccent,
            ),
          ),
          const SizedBox(height: 24),
          Text('Your mind is blank...', style: AppTextStyles.titleLarge),
          const SizedBox(height: 8),
          Text('Tap + to add your first note', style: AppTextStyles.bodyMedium),
        ],
      ),
    );
  }

  Future<bool> _showDeleteConfirm(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete note?', style: AppTextStyles.titleMedium),
        content: Text(
          'This cannot be undone.',
          style: AppTextStyles.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Delete',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}
