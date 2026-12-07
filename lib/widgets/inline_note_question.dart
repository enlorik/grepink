import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/claim_deduplication_result.dart';
import '../models/claim_review_item.dart';
import '../models/grounded_answer_provider_outcome.dart';
import '../providers/claim_review_provider.dart';
import '../providers/knowledge_ingestion_provider.dart';
import '../services/note_question_session.dart';

/// Generates directly into the open draft, never saving to the database.
class InlineNoteQuestion extends ConsumerStatefulWidget {
  final NoteQuestionSession session;
  final bool compact;
  final bool Function(String markdown) onAnswer;
  final VoidCallback onClose;
  final String insertionLabel;

  const InlineNoteQuestion({
    super.key,
    required this.session,
    required this.onAnswer,
    required this.onClose,
    this.compact = false,
    this.insertionLabel = 'End of note',
  });

  @override
  ConsumerState<InlineNoteQuestion> createState() => _InlineNoteQuestionState();
}

class _InlineNoteQuestionState extends ConsumerState<InlineNoteQuestion> {
  final _question = TextEditingController();
  NoteQuestionMode _mode = NoteQuestionMode.fresh;
  bool _busy = false;
  bool _inserted = false;
  String? _error;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final question = _question.text.trim();
    if (_busy || question.isEmpty) return;
    final session = widget.session;
    final mode = _mode;
    setState(() {
      _busy = true;
      _inserted = false;
      _error = null;
    });
    try {
      final provider = await ref.read(groundedAnswerProviderProvider.future);
      if (!mounted || !identical(session, widget.session)) return;
      final outcome = await provider.fetchGroundedAnswer(
        session.request(question, mode),
      );
      if (!mounted || !identical(session, widget.session)) return;
      if (outcome is! GroundedAnswerSuccess || outcome.answer.isEmpty) {
        setState(
          () => _error = switch (outcome) {
            GroundedAnswerNotConfigured() =>
              'Add your Brave Answers API key in Settings.',
            GroundedAnswerUnauthorized() =>
              'Brave rejected the API key; check Settings.',
            GroundedAnswerRateLimited() =>
              'Brave is rate limiting requests; try again later.',
            GroundedAnswerPlanUnavailable() =>
              'Your Brave plan does not include Answers.',
            GroundedAnswerEmpty() || GroundedAnswerSuccess() =>
              'Brave returned no answer; your note is unchanged.',
            _ =>
              'Could not reach Brave; your question and note are still here.',
          },
        );
        return;
      }
      final answer = outcome.answer;
      final claims = ref.read(claimExtractionServiceProvider).extract(answer);
      // Classify against local notes the same way the search/review flow
      // does, so only genuinely-new or better-sourced claims auto-insert.
      // Contradictions and uncertain matches need human review and have no
      // review UI here, so they are dropped rather than silently inserted.
      final localEvidence = await ref
          .read(localEvidenceRetrieverProvider)
          .retrieve(question);
      if (!mounted || !identical(session, widget.session)) return;
      final classified = await ref
          .read(claimDeduplicationServiceProvider)
          .classify(claims, localEvidence);
      final novel = classified.where(
        (r) =>
            r.classification == ClaimNoveltyClassification.newClaim ||
            r.classification == ClaimNoveltyClassification.betterSource,
      );
      final draft = ref
          .read(selectedClaimsDraftBuilderProvider)
          .build(
            question: question,
            providerName: answer.providerName,
            citations: answer.citations,
            selected: novel
                .map(
                  (result) => ClaimReviewItem(
                    id: result.claim.id,
                    text: result.claim.text,
                    sourceOrder: result.claim.order,
                    classification: result.classification,
                    citationUrls: result.citationUrls,
                    citationTitles: result.claim.citationTitles,
                    evidence: result.claim.evidence,
                    evidenceMapped: result.claim.evidenceMapped,
                    citationUncertain: result.claim.citationUncertain,
                    selectedByDefault: true,
                    reason: result.reason,
                    matchedLocalEvidenceIds: result.matchedLocalEvidence
                        .map((e) => e.id)
                        .toList(),
                    matchedLocalEvidenceTitles: result.matchedLocalEvidence
                        .map((e) => e.title)
                        .toList(),
                    canBeSaved: true,
                  ),
                )
                .toList(),
          );
      if (!draft.shouldSave) {
        setState(
          () => _error = claims.isEmpty
              ? 'No readable answer was returned; your note is unchanged.'
              : 'Nothing new to add — this matches what\'s already in your note; your note is unchanged.',
        );
        return;
      }
      if (!widget.onAnswer(draft.markdownContent)) return;
      session.accept(question, answer.answerText, mode);
      if (_question.text.trim() == question) _question.clear();
      setState(() {
        _mode = NoteQuestionMode.continuePrevious;
        _inserted = true;
      });
    } catch (_) {
      if (mounted && identical(session, widget.session)) {
        setState(
          () => _error = 'Could not add the answer; your note is unchanged.',
        );
      }
    } finally {
      if (mounted && identical(session, widget.session)) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(widget.compact ? 6 : 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButton<NoteQuestionMode>(
                key: const Key('note-question-mode'),
                value: _mode,
                isExpanded: true,
                isDense: true,
                items: [
                  const DropdownMenuItem(
                    value: NoteQuestionMode.fresh,
                    child: Text('New question'),
                  ),
                  DropdownMenuItem(
                    value: NoteQuestionMode.continuePrevious,
                    enabled: widget.session.hasHistory,
                    child: const Text('Continue previous'),
                  ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _mode = value!),
              ),
            ),
            IconButton(
              tooltip: 'Close questions',
              onPressed: _busy ? null : widget.onClose,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
        if (!widget.compact || _inserted)
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              liveRegion: _inserted,
              child: Text(
                _inserted
                    ? 'Inserted into your draft; Save to keep it.'
                    : _mode == NoteQuestionMode.fresh
                    ? '${widget.insertionLabel} · Added to draft; Save to keep'
                    : 'Uses recent exchanges in this open note · Save to keep',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('ask-question-field'),
                controller: _question,
                minLines: 1,
                maxLines: widget.compact ? 1 : 3,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _ask(),
                decoration: const InputDecoration(
                  hintText: 'Ask and add to this note…',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              key: const Key('ask-note-button'),
              tooltip: 'Add answer to note',
              onPressed: _busy ? null : _ask,
              icon: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.arrow_upward),
            ),
          ],
        ),
        if (_error != null)
          Text(
            _error!,
            key: const Key('note-question-error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );
}
