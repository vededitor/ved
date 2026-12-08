# Debugger console adapters and ownership

Rank 439 translates all 23 production functions and the action documentation
comment from `crates/debugger_ui/src/session/running/console.rs`, pinned revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Source-only test helpers are excluded.

## Editor and asynchronous output services

`Host` supplies missing Editor, Session, StackFrameList, VariableList, terminal
parser/color conversion, theme, and native GPUI services. Constructor configurations
preserve every source editor option. The console owns its editor/session/list/focus
handles and subscription leases. The query completion provider retains a Weak
console handle. Native constructors must apply the requested settings, and their
IDs must remain stable for the entity lifetime.

`update_output` creates one retained cancellable lease and an `OutputRequest`
containing the captured session Arc, previous token and weak console. The scheduler
runs `process_output` in the appropriate UI/async context; `session_output` is the
native session update boundary. Session/context failure and unchanged tokens clear
the in-flight lease. An append failure is logged but still advances the processed
token, as in the Rust source. Completed native tasks must release safely when their
own retained handle is taken at the end of the completion.

`add_messages` reads the initial byte length, prepares output and color spans, then
updates the editor. `prepare_messages` performs Unicode trailing-whitespace trimming,
adds exactly one newline per event, calls the external ANSI parser, and accumulates
byte offsets. `apply_messages` preserves read-only toggling, move-to-end, insertion,
foreground and background anchors, highlight keys, and notification. Background
providers retain terminal colors and resolve against the current theme, including
the default-background override to `terminal_background`. Native asynchronous
adapters may run preparation in the background, but must preserve ordering and the
snapshot used for the final highlight anchors.

## History and completions

The history handle owns the missing SearchHistory plus SearchHistoryCursor pair.
Its adapter uses `ReplacePreviousIfContains`, applies `add` to that cursor, and
implements previous/next/reset according to that source module. The console
implements the original call order and deferred query-bar clearing; evaluation
uses Repl context and no additional evaluate options. Watch always evaluates and
adds a watcher only when an opened frame exists.

The completion classifier adapter applies `CharScopeContext::Completion`. Local
code preserves first-character word triggering, whole-string explicit trigger
matching, and the permissive fallback when no trigger list or live console exists.
Variable candidates are deduplicated while replacing duplicate documentation with
the latest value. The external fuzzy matcher receives the whole query buffer,
source flags and limit 10. Candidate IDs and character bags preserve the Rust data.

DAP requests start through `start_client_completions` before the immutable text
snapshot is captured, then are awaited through `await_client_completions`. The
translation maps all completion fields, optional text/sort/detail handling,
three-digit type ordering and ASCII-only lowercase fallback. Replacement ranges
use the original descending proper-prefix search and clip the starting byte offset
left to a UTF-8 boundary. Native snapshot adapters resolve incoming anchors into
that snapshot's byte offsets and preserve buffer/version identity when converting
these range descriptions back to native anchors.

## UI boundary and verification

`Node` descriptions retain editor/focus owners and encode running-only query UI,
key contexts/actions, editor styles, split-button layout and watch menu availability.
A native menu adapter uses the `watch` command to construct the `Watch Expression`
entry with the supplied keybinding focus target. The source's native UI plumbing
remains a typed integration boundary.

Ten behavior groups cover editor options, Unicode output and highlight offsets,
history/evaluation/watch sequencing, task deduplication and error token advancement,
source replacement examples, variable alias documentation, DAP mapping and errors,
trigger rules, rendering/focus, and weak/subscription release. Imported positive and
moved-request negative fixtures exercise ownership. The batch gate uses current
upstream `-ownership`, normal execution and ASAN/UBSAN with `detect_leaks=0`; explicit
Arc/Weak checks cover the translated subscription and callback lifetimes.
