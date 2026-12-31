import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:flutter/services.dart';

import '../models/grounded_answer.dart';
import '../services/note_document_blocks.dart';
import '../services/markdown_list_lines.dart';
import '../services/source_page_loader.dart';
import 'source_page_reader.dart';
import 'source_figure.dart';
import '../services/source_image_loader.dart';
import 'live_markdown_controller.dart';
import 'reading_markdown_style.dart';
import 'code_block_syntax_highlighter.dart';
import 'evidence_workspace.dart';
import '../services/note_source_document.dart';
import '../theme/app_colors.dart';

/// A numbered marker alone on its own line - e.g. imported from a `<li>`
/// that wraps only a nested list, with no text of its own - reads as one
/// list item together with the plain-text line directly below it. Parse
/// the two lines as if the marker and its text sat on the same source
/// line, without rewriting the stored source or loosening
/// [MarkdownListLine.parse]'s own whitespace-after-marker rule.
MarkdownListLine? _bareNumberedMarkerList(String source) {
  final bareLine = RegExp(r'^[ \t]*\d{1,9}[.)][ \t]*\n').firstMatch(source);
  if (bareLine == null) return null;
  final breakAt = source.indexOf('\n');
  return MarkdownListLine.parse(
    '${source.substring(0, breakAt)} ${source.substring(breakAt + 1)}',
  );
}

/// A source range that just landed in the document, paired with a
/// [generation] token so the same range inserted twice still re-triggers
/// the fade-in highlight instead of being treated as unchanged.
class NoteInsertHighlight {
  final int start;
  final int end;
  final int generation;
  const NoteInsertHighlight(this.start, this.end, this.generation);
}

/// A document and its evidence occupy their own layout bounds, never an overlay.
/// Passage edits are drafts; the notebook's explicit Save remains authoritative.
class NoteReadingView extends StatefulWidget {
  final String content;
  final ScrollController? scrollController;
  final bool editable;
  final ValueChanged<String>? onChanged;
  final SourcePageLoader? sourceLoader;
  final SourceImageLoader? imageLoader;
  final EvidenceController? evidence;
  final ValueChanged<int>? onAddBelow;
  final NoteInsertHighlight? highlight;
  const NoteReadingView({
    super.key,
    required this.content,
    this.scrollController,
    this.editable = false,
    this.onChanged,
    this.sourceLoader,
    this.imageLoader,
    this.evidence,
    this.onAddBelow,
    this.highlight,
  });
  @override
  State<NoteReadingView> createState() => _NoteReadingViewState();
}

class _NoteReadingViewState extends State<NoteReadingView> {
  final _sourceScroll = ScrollController();
  final _editor = LiveMarkdownController();
  final _editorFocus = FocusNode();
  String _editPrefix = '', _editLinks = '', _passageText = '';
  int _editGeneration = 0;
  int? _hotBlock;
  bool _hasMouse = false;

  @override
  void initState() {
    super.initState();
    _editorFocus.addListener(() {
      if (_editorFocus.hasFocus || _editing == null) return;
      final generation = _editGeneration;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            generation == _editGeneration &&
            !_editorFocus.hasFocus &&
            _editing != null) {
          _finish();
        }
      });
    });
  }

  List<GroundedAnswerCitation> _sources = [];
  int _sourceIndex = 0;
  NoteDocumentBlock? _editing;
  String _before = '', _after = '', _original = '';
  String? _lastEmission;

  @override
  void dispose() {
    _sourceScroll.dispose();
    _editor.dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(NoteReadingView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content != widget.content &&
        widget.content != _lastEmission) {
      _editing = null;
      _sources = [];
    }
    if (!widget.editable) _editing = null;
  }

  List<String> _urls(String markdown) {
    final result = <String>{};
    void visit(md.Node node) {
      if (node is! md.Element) return;
      final href = node.attributes['href'];
      if (href != null &&
          ['http', 'https'].contains(Uri.tryParse(href)?.scheme)) {
        result.add(href);
      }
      for (final child in node.children ?? <md.Node>[]) {
        visit(child);
      }
    }

    final doc = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored);
    for (final node in doc.parseLines(markdown.split('\n'))) {
      visit(node);
    }
    return result.toList();
  }

  List<GroundedAnswerCitation> _noteSources() {
    final result = {
      for (final c in NoteSourceDocument.sources(widget.content)) c.url: c,
    };
    for (final url in _urls(
      NoteSourceDocument.visibleMarkdown(widget.content),
    )) {
      result.putIfAbsent(
        url,
        () => GroundedAnswerCitation(
          id: url,
          title: Uri.parse(url).host,
          url: url,
        ),
      );
    }
    return result.values.toList();
  }

  String _passagePlain(String markdown) =>
      NoteSourceDocument.plainText(markdown);

  void _inspect(List<String> urls, {String? selected, String? passage}) {
    if (urls.isEmpty) {
      if (widget.evidence != null && passage != null) {
        widget.evidence!.inspect(passage, []);
      }
      return;
    }
    final matches = NoteSourceDocument.forPassage(
      widget.content,
      passage ?? _passageText,
      urls,
    );
    if (widget.evidence != null) {
      widget.evidence!.inspect(
        passage ?? _passageText,
        NoteSourceDocument.forPassage(
          widget.content,
          passage ?? _passageText,
          urls,
        ),
      );
      return;
    }
    final index = selected == null ? 0 : urls.indexOf(selected);
    if (_sources.map((c) => c.url).join('\n') == urls.join('\n') &&
        selected == null &&
        (passage == null || passage == _passageText)) {
      return;
    }
    setState(() {
      _sources = matches;
      _sourceIndex = index < 0 ? 0 : index;
      if (passage != null) _passageText = passage;
    });
    if (_sourceScroll.hasClients) _sourceScroll.jumpTo(0);
  }

  void _wheel(PointerSignalEvent event) {
    if (widget.evidence != null) {
      widget.evidence!.wheel(event);
      return;
    }
    if (event is! PointerScrollEvent ||
        !_sourceScroll.hasClients ||
        _sourceScroll.position.maxScrollExtent <= 0) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _sourceScroll.jumpTo(
        (_sourceScroll.offset + event.scrollDelta.dy)
            .clamp(0.0, _sourceScroll.position.maxScrollExtent)
            .toDouble(),
      );
    });
  }

  void _edit(NoteDocumentBlock block, {TextSelection? initialSelection}) {
    final source = NoteSourceDocument.withoutMetadata(
      widget.content,
      trim: false,
    );
    final list = MarkdownListLine.parse(block.markdown);
    final prefix = list?.prefix ?? '';
    var body = block.markdown.substring(prefix.length);
    final links = RegExp(
      r'(?:\s*\[Source(?: \d+)?\]\((?:<[^>]+>|[^)]+)\))+$',
    ).firstMatch(body);
    // Citation suffixes are protected from ordinary prose editing.
    final suffix = links?.group(0) ?? '';
    if (links != null) body = body.substring(0, links.start);
    final selection = initialSelection != null
        ? TextSelection(
            baseOffset: initialSelection.baseOffset.clamp(0, body.length),
            extentOffset: initialSelection.extentOffset.clamp(0, body.length),
          )
        : TextSelection.collapsed(offset: body.length);
    _editGeneration++;
    setState(() {
      _editing = block;
      _before = source.substring(0, block.start);
      _after = source.substring(block.end);
      _original = block.markdown;
      _editPrefix = prefix;
      _editLinks = suffix;
      _editor.value = TextEditingValue(text: body, selection: selection);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing != null) _editorFocus.requestFocus();
    });
  }

  // Maps a tap's local position to a character offset in [text] using the
  // same style/width the reading view just rendered it at, so entering edit
  // mode lands the cursor near where the tap actually was instead of always
  // jumping to the end. This is exact for plain prose; a passage with inline
  // markdown (bold/links/etc.) renders fewer visible characters than the raw
  // text it's hit-tested against, so the mapping is only approximate there.
  TextPosition _tapPosition(Offset local, String text, TextStyle? style, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    return painter.getPositionForOffset(local);
  }

  void _emitRaw(String markdown) {
    final metadata = NoteSourceDocument.encode(
      NoteSourceDocument.sources(widget.content),
    );
    _lastEmission =
        '$_before$markdown$_after${metadata.isEmpty ? '' : '\n\n$metadata'}';
    widget.onChanged?.call(_lastEmission!);
  }

  void _emit(String value) => _emitRaw('$_editPrefix$value$_editLinks');
  void _finish({bool cancel = false}) {
    if (_editing == null) return;
    if (cancel) _emitRaw(_original);
    _editGeneration++;
    setState(() => _editing = null);
    _editorFocus.unfocus();
  }

  void _indent(bool outdent) {
    if (MarkdownListLine.parse('$_editPrefix${_editor.text}') != null) {
      setState(() {
        _editPrefix = outdent
            ? _editPrefix.replaceFirst(RegExp(r'^(?: {1,2}|\t)'), '')
            : '  $_editPrefix';
      });
      _emit(_editor.text);
    } else {
      if (outdent) return;
      final selection = _editor.selection;
      if (!selection.isValid) return;
      final text = _editor.text.replaceRange(
        selection.start,
        selection.end,
        outdent ? '' : '  ',
      );
      _editor.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(
          offset: selection.start + (outdent ? 0 : 2),
        ),
      );
      _emit(text);
    }
  }

  Widget _passage(
    NoteDocumentBlock block,
    int index, [
    NoteDocumentBlock? previousBlock,
  ]) {
    final visible = NoteSourceDocument.visibleMarkdown(block.markdown);
    final originalList = MarkdownListLine.parse(block.markdown) ??
        _bareNumberedMarkerList(block.markdown);
    final list =
        MarkdownListLine.parse(visible) ?? _bareNumberedMarkerList(visible);
    final body = list?.body ?? visible;
    final urls = _urls(body);
    final editing = _editing?.start == block.start;
    final canEdit = widget.editable && widget.onChanged != null;
    final markdownStyle = readingMarkdownStyle(context);
    final style = markdownStyle.p;
    final emptyMarker = RegExp(r'^\s*[-+*•●◦▪]\s*$').hasMatch(block.markdown);
    if (emptyMarker && !editing) return const SizedBox.shrink();
    Widget content;
    if (editing) {
      content = TextFieldTapRegion(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                _finish(cancel: true),
            const SingleActivator(LogicalKeyboardKey.enter, control: true):
                _finish,
            const SingleActivator(LogicalKeyboardKey.tab): () => _indent(false),
            const SingleActivator(LogicalKeyboardKey.tab, shift: true): () =>
                _indent(true),
          },
          child: Semantics(
            label: 'Edit this line',
            child: TextField(
              key: const Key('active-passage-editor'),
              controller: _editor,
              focusNode: _editorFocus,
              autofocus: true,
              minLines: 1,
              maxLines: null,
              style: style,
              keyboardType: TextInputType.multiline,
              // `done` made plain Enter submit (via onSubmitted) and exit
              // edit mode instead of starting a new line - exactly the
              // behavior a real word processor doesn't have, and a real,
              // reproducible way to silently lose whatever was typed right
              // after. Finishing the edit explicitly is Escape/Ctrl+Enter
              // (see the CallbackShortcuts above); plain Enter should just
              // write a newline, like every other multiline editor.
              textInputAction: TextInputAction.newline,
              decoration: const InputDecoration(
                isCollapsed: true,
                contentPadding: EdgeInsets.zero,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'Write…',
              ),
              onChanged: _emit,
              onTapOutside: (_) => _editorFocus.unfocus(),
            ),
          ),
        ),
      );
    } else {
      content = LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth =
              constraints.hasBoundedWidth ? constraints.maxWidth : 560.0;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            // A combined onTapUp + onDoubleTapDown would make Flutter delay
            // every single tap by kDoubleTapTimeout (~300ms) to see whether a
            // second tap follows - trading away instant tap-to-edit for a
            // double-click-select that the TextField this becomes already
            // provides for free once it's focused. Not worth that latency on
            // every single tap, so only tap position is handled here.
            onTapUp: canEdit
                ? (details) => _edit(
                      block,
                      initialSelection: TextSelection.collapsed(
                        offset: _tapPosition(
                          details.localPosition,
                          body,
                          style,
                          maxWidth,
                        ).offset,
                      ),
                    )
                : null,
            child: MarkdownBody(
              data: body.trim().isEmpty && canEdit ? 'Start writing…' : body,
              builders: {
                'a': _SourceLinkBuilder(
                  (url, _) => _inspect(
                    urls.isEmpty ? [url] : urls,
                    selected: url,
                    passage: _passagePlain(body),
                  ),
                ),
              },
              onTapLink: (label, href, title) {
                if (href != null) {
                  _inspect(
                    urls.isEmpty ? [href] : urls,
                    selected: href,
                    passage: _passagePlain(body),
                  );
                }
              },
              sizedImageBuilder: (config) => ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SourceFigure(
                  figure: SourcePageImage(
                    config.uri.toString(),
                    config.alt ?? 'Note image',
                    0,
                  ),
                  loader: widget.imageLoader,
                  attribution: 'Note image · ${config.uri.host}',
                ),
              ),
              styleSheet: markdownStyle,
              syntaxHighlighter: CodeBlockSyntaxHighlighter(
                markdownStyle.code!,
                fencedCodeLanguages(body),
              ),
            ),
          );
        },
      );
    }
    // A plain paragraph directly under a list item (no blank line of its own
    // kind in between - just the next block) reads as that item's headline
    // continuing into an explanation, not a new unrelated paragraph. Indent
    // it to sit under the item's text, without giving it a bullet of its own
    // - a deliberate "headline + explanation" look instead of an arbitrary
    // mix of bulleted and unbulleted lines for closely related content.
    final previousList = previousBlock != null
        ? MarkdownListLine.parse(previousBlock.markdown) ??
            _bareNumberedMarkerList(previousBlock.markdown)
        : null;
    final isSpecialBlock = RegExp(
      r'^\s{0,3}(#{1,6}\s|`{3,}|~{3,}|>|\|)',
    ).hasMatch(block.markdown);
    final isListContinuation =
        !editing && originalList == null && previousList != null && !isSpecialBlock;
    final indent = originalList?.indent ??
        (isListContinuation ? previousList.indent : 0);
    final continuationInset = isListContinuation ? 24.0 : 0.0;
    // Two bullets in a row should read as one tight list, not as separate
    // paragraphs - so only give the block its usual top gap when it isn't
    // directly continuing the list above it. A blank line between two
    // bullets is a deliberate loose list and keeps the normal gap.
    final isConsecutiveListItem = !editing &&
        originalList != null &&
        previousList != null &&
        !block.gapBefore;
    // A fenced code block's hard-edged box reads as "touching" whatever
    // sits right below it at the normal 4px passage gap - give it more
    // breathing room so a following link or paragraph doesn't look like
    // it's still inside the code block.
    final previousIsFencedCodeBlock = previousBlock != null &&
        RegExp(r'^\s{0,3}(`{3,}|~{3,})').hasMatch(previousBlock.markdown);
    final topPadding = isConsecutiveListItem
        ? 0.0
        : previousIsFencedCodeBlock
            ? 16.0
            : 4.0;
    if (canEdit && widget.onAddBelow != null) {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: content),
          Focus(
            onFocusChange: (focused) {
              if (mounted && focused) setState(() => _hotBlock = block.start);
            },
            child: Opacity(
              opacity: !_hasMouse || _hotBlock == block.start ? 1 : 0,
              child: IconButton(
                tooltip: 'Add information below this passage',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: const EdgeInsets.all(6),
                onPressed: () => widget.onAddBelow!(block.end),
                icon: const Icon(Icons.add, size: 16),
              ),
            ),
          ),
        ],
      );
    }
    final highlight = widget.highlight;
    final highlighted =
        !editing &&
        highlight != null &&
        block.start < highlight.end &&
        block.end > highlight.start;
    final passage = MouseRegion(
      onEnter: (event) {
        if (event.kind == PointerDeviceKind.mouse && mounted) {
          setState(() {
            _hasMouse = true;
            _hotBlock = block.start;
          });
        }
        _inspect(urls, passage: _passagePlain(body));
      },
      onExit: (_) {
        if (mounted && _hotBlock == block.start) {
          setState(() => _hotBlock = null);
        }
      },
      onHover: (_) => _inspect(urls, passage: _passagePlain(body)),
      cursor: canEdit ? SystemMouseCursors.text : MouseCursor.defer,
      child: Listener(
        key: ValueKey('note-passage-$index'),
        behavior: HitTestBehavior.opaque,
        onPointerSignal: urls.isEmpty ? null : _wheel,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            indent * 8.0 + continuationInset,
            topPadding,
            0,
            4,
          ),
          child: list == null
              ? content
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        RegExp(r'^\d').hasMatch(list.marker)
                            ? list.marker
                            : '•',
                        style: style,
                      ),
                    ),
                    Expanded(child: content),
                  ],
                ),
        ),
      ),
    );
    return highlighted
        ? _InsertHighlightFade(
            key: ValueKey(
              'note-passage-highlight-${highlight.generation}-${block.start}',
            ),
            child: passage,
          )
        : passage;
  }

  Widget _inspector() {
    final source = _sources[_sourceIndex];
    return Container(
      key: const Key('saved-note-source-preview'),
      decoration: const BoxDecoration(
        color: AppColors.backgroundStart,
        border: Border(left: BorderSide(color: AppColors.dividerBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Sources · ${_sourceIndex + 1} of ${_sources.length}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Close source',
                  onPressed: () => setState(() => _sources = []),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          ),
          if (_sources.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (var i = 0; i < _sources.length; i++)
                    ChoiceChip(
                      label: Text('${i + 1}'),
                      selected: i == _sourceIndex,
                      selectedColor: AppColors.primaryAccent.withValues(
                        alpha: .28,
                      ),
                      backgroundColor: AppColors.surface,
                      onSelected: (_) {
                        setState(() => _sourceIndex = i);
                        if (_sourceScroll.hasClients) _sourceScroll.jumpTo(0);
                      },
                    ),
                ],
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              key: const Key('saved-source-scroll'),
              controller: _sourceScroll,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SourcePageReader(
                    url: source.url,
                    sourceTitle: source.title,
                    imageLoader: widget.imageLoader,
                    passage: _passageText,
                    savedExcerpt: source.snippet,
                    loader: widget.sourceLoader,
                  ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: source.url));
                    },
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Copy original page link'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Rebuilds the displayed block list while a passage is being edited,
  // keeping every block's source range stable (see the comment at the call
  // site) while still reporting an accurate [NoteDocumentBlock.gapBefore]
  // for each one. Parsing `_before`/`_after` in isolation can't tell a real
  // blank line from the single newline that always separates them from the
  // edited block, so gaps are looked up from a parse of the unedited
  // original text instead and keyed by each block's original start offset.
  List<NoteDocumentBlock> _editingBlocks() {
    final original = '$_before$_original$_after';
    final gapByStart = {
      for (final b in noteDocumentBlocks(original)) b.start: b.gapBefore,
    };
    final shift =
        _before.length + _editPrefix.length + _editor.text.length + _editLinks.length;
    return [
      ...noteDocumentBlocks(_before)
          .where((b) => b.markdown.trim().isNotEmpty)
          .map((b) => NoteDocumentBlock(
                b.start,
                b.end,
                b.markdown,
                gapBefore: gapByStart[b.start] ?? b.gapBefore,
              )),
      NoteDocumentBlock(
        _editing!.start,
        _editing!.end,
        '$_editPrefix${_editor.text}$_editLinks',
        gapBefore: gapByStart[_editing!.start] ?? false,
      ),
      ...noteDocumentBlocks(_after)
          .where((b) => b.markdown.trim().isNotEmpty)
          .map(
            (b) => NoteDocumentBlock(
              shift + b.start,
              shift + b.end,
              b.markdown,
              gapBefore: gapByStart[_editing!.end + b.start] ?? b.gapBefore,
            ),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.hasBoundedHeight
            ? constraints.maxHeight
            : 600.0;
        final source = NoteSourceDocument.withoutMetadata(
          widget.content,
          trim: false,
        );
        // Keep surrounding blocks stable while the active passage changes length.
        var blocks = _editing == null
            ? noteDocumentBlocks(source)
            : _editingBlocks();
        // Keep generated link directories in storage, with a compact reader entry.
        if (_noteSources().isNotEmpty && _editing == null) {
          final directory = blocks.indexWhere(
            (b) => b.markdown.trim() == '## Sources',
          );
          if (directory >= 0 &&
              blocks
                  .skip(directory + 1)
                  .every(
                    (b) => b.markdown
                        .trim()
                        .split('\n')
                        .every(
                          (line) => RegExp(
                            r'^- (?:.+ — )?https?://\S+\s*$',
                          ).hasMatch(line),
                        ),
                  )) {
            blocks = blocks.take(directory).toList();
          }
        }
        final article = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: widget.scrollController,
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 64),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth < 1000
                          ? double.infinity
                          : 900,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < blocks.length; i++)
                          _passage(
                            blocks[i],
                            i,
                            i > 0 ? blocks[i - 1] : null,
                          ),
                        if (widget.evidence == null &&
                            _noteSources().isNotEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              icon: const Icon(Icons.link, size: 16),
                              label: Text(
                                'All note sources (${_noteSources().length})',
                              ),
                              onPressed: () => _inspect(
                                _noteSources().map((c) => c.url).toList(),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
        return SizedBox(
          height: height,
          child: widget.evidence != null || _sources.isEmpty
              ? article
              : constraints.maxWidth >= 850
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: article),
                    SizedBox(width: 300, child: _inspector()),
                  ],
                )
              : Column(
                  children: [
                    if (height >= 420) Expanded(child: article),
                    SizedBox(
                      height: height < 420 ? height : height * .4,
                      child: _inspector(),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

/// Fades a soft accent background out behind a just-inserted passage once,
/// driven entirely by this widget's key: a new key (new generation) restarts
/// the fade; an unchanged key lets [TweenAnimationBuilder] stay settled at 0.
class _InsertHighlightFade extends StatelessWidget {
  final Widget child;
  const _InsertHighlightFade({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.0, end: 0.0),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOut,
      builder: (context, value, child) => DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.primaryAccent.withValues(alpha: value * .35),
          borderRadius: BorderRadius.circular(6),
        ),
        child: child,
      ),
      child: child,
    );
  }
}

class _SourceLinkBuilder extends MarkdownElementBuilder {
  final void Function(String, String) inspect;
  _SourceLinkBuilder(this.inspect);
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    final href = element.attributes['href'];
    if (href == null) return null;
    final label = element.textContent;
    if (RegExp(
      r'^Source(?: \d+)?$',
      caseSensitive: false,
    ).hasMatch(label.trim())) {
      return const SizedBox.shrink();
    }
    return Text(label, style: preferredStyle);
  }
}
