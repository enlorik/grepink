# Questions inside notes

The note's Ask button now opens a compact composer below the rendered document.
Successful answers are inserted into the current draft automatically, with their
source links and passage metadata; click a passage to edit it and use Save to
persist the draft. Add below still chooses a passage; ordinary Ask appends to the
end. Editing while a request is running preserves the current draft and safely
falls back to appending if a previously selected offset becomes stale.

## Fresh question or follow-up

Brave's official Answers schema accepts exactly one `user` message, rather than
a native multi-turn conversation or a stored chat ID:
https://api-dashboard.search.brave.com/api-reference/ai/answers

- New question sends only the question and starts a new chain on success.
- Continue previous includes recent successful questions and answers in that one
  user message and asks Brave to use fresh web sources.
- Only this open note's in-memory exchanges are included, never the whole note or
  other notes; switching notes or restarting clears that context.
- Context is bounded to four exchanges and 8,000 characters; long answers are
  shortened, so this is a follow-up aid rather than unlimited chat memory.
- Failed requests do not change the chain, clear the question, or save anything.
- Hiding the composer retains it; an already-running request can still finish into
  that note's draft, while changing notes invalidates its insertion callback.

The separate global research/review screen remains available from Search.
Inline answers do not run novelty grouping or require selection first; the
existing source extraction and draft builder preserve their citation mapping.
Unattributed passages remain unattributed rather than receiving invented proof.
This change introduces no new provider, API key, database migration, or sync data.

## Verification for this change

Focused provider, session, extraction, draft-builder, and portable-source tests
passed locally: 67 tests using the standalone Dart test runner with the same
production services and HTTP fakes. Flutter widget tests were updated and added
for inline insertion, explicit Save, keyboard layouts, continuation, failures,
concurrent edits, and late replies after a note switch; those require the full
Flutter CI run before this update can be considered verified.
