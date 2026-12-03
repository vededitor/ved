# OpenAI completion translation and adapters

`openaicompletion` translates the 37 production functions and their closures in
`crates/open_ai/src/completion.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Production occupies lines 1–1547;
the inline test module at lines 1548–4995 is excluded under `top 200.txt`'s scope.
The complete source is 181,931 bytes. Its 29 production comment entries are
preserved verbatim in `source_comments.v`, with adapted comments alongside code.

## Executable behavior

`into_open_ai` owns its input request. It preserves user-message Unicode
whitespace filtering, adjacent-role grouping, assistant reasoning boundaries,
interleaved reasoning and signatures, tool replay restrictions, image content,
max-token parameter selection, cache-key precedence, temperature eligibility,
service tiers, parallel-tool capabilities and streaming controls.

`into_open_ai_response` owns its input request. Initial system instructions are
retained before provider compaction windows; later system instructions stay in
their transcript position. Matching compaction windows replace all earlier
generated items and replay bookkeeping. Windows from other backends are ignored;
malformed matching windows fail explicitly. Reasoning items deduplicate by id,
message phases normalize to the two supported values, custom/function tool kinds
survive replay, and assistant images become the source's omission text.

`map_event(mut mapper, event)` mutably borrows its state and consumes the event. All source event
branches are implemented: text/thinking, summary separators, function/custom
tool deltas and completions, JSON parse errors, fallback output processing,
metadata updates, refusals, usage accounting, completion/incomplete precedence,
provider error classification and compaction start/finish bookkeeping. An
unfinished compaction item makes a completed response fail. Unknown or deliberately
ignored source events yield no completion events. Missing tool identifiers produce
diagnostics, matching the source's logging and skip behavior.

`chat_request_to_json` and `response_request_to_json` are executable adapters for
the sibling wire structs. They preserve absence versus null, empty collections,
one-text versus multipart chat content, tagged variants, zero/false option values,
and the leading/provider/generated ordering of Responses input. Provider JSON
retains all unknown fields; canonical object-key ordering has no wire meaning.

## Ownership

The module requires `v -ownership`. Strings, collections, requests, tool payloads
and mapper state are owning V values. Read methods borrow with `&`; state updates
use `mut`. Independent snapshots clone explicitly. `SharedText` and `SharedJson`
use `sync.arc.Arc`, so cloning Rust `Arc<str>` or `Arc<Value>` retains the same
allocation. Accessors borrow the complete owner with `&SharedText` or
`&SharedJson` and return independent copied values. Raw references into the Arc
allocation are not exposed: the pinned compiler rejects scope escape through
an inner getter but does not reliably reject moving that owner while the returned
reference remains live. The supported direct owner borrow is checked separately.
Standard-library JSON parsing uses V's documented library
value semantics and therefore still relies on the selected garbage collector for
library-internal allocations.

`map_stream` consumes both the mapper and the supplied `ResponseEventSource`.
The returned `MappedResponseStream` owns the source and event queue, produces
Pending/Ready/Done distinctly, preserves source errors, and cancels the source
exactly once on explicit close, exhaustion or scope exit. No `unsafe` block
suppresses an ownership diagnostic.

Rust `Option<Arc<Value>>` is represented by an empty or one-element owning
`[]SharedJson`. Both public request conversion functions reject arrays containing
more than one element. Borrowed content accessors return owning snapshots that
callers take with `pop()`, preserving the shared tool-name allocation. These
forms avoid the pinned compiler's duplicate cleanup of extracted owning Option
payloads. They preserve absence separately from present empty JSON.

APIs returning owned values are ordinary functions with explicit borrowed or
mutable receiver parameters. This source lowering is needed because the pinned
compiler fails to find some module-method cleanup plans and loses ownership
metadata for some method results; the equivalent free functions release those
locals and correctly transfer results. Only `Arc.clone`, scalar strong-count
accessors, the native source trait hooks and `Drop` retain method syntax.
The stream stores its state in an owning zero-or-one array. Closing cancels the
source, pops and destroys the state, and replaces the empty array so its backing
allocation is released. Cancellation and final Arc release are tested separately.

Owned optional wire fields pass through the consuming `owned_optional` function
before their payload is unpacked. A borrowed field acquires an independent owner
at that call boundary. Owning map lookups check membership and clone the indexed
value. The native stream boundary explicitly destroys each consumed `SourcePoll`.
These patterns preserve retention without relying on an unretained optional or
map binding. The event dispatcher uses separate branch functions, and missing
call entries return before declaring an owned local snapshot. This avoids the
pinned compiler's duplicate cleanup of promoted owners returned from a nested
guard. An accessor transfers its already-acquired optional payload directly,
so the temporary payload does not need another clone and cleanup.

## Remaining sibling boundaries

| Boundary | Contract and default |
| --- | --- |
| `CompletionAdapters.fix_streamed_json` | Supplies the existing `language_model_core::fix_streamed_json`/`partial_json_fixer` behavior. The default accepts complete valid JSON but returns an explicit missing-adapter error for an incomplete prefix. The mapper consequently emits no partial event for that prefix; final argument parsing and later valid deltas remain operational. Inject the real sibling helper to recover every upstream partial event. |
| `CompletionAdapters.parse_tool_arguments` | Implemented locally: empty strings mean `{}`, otherwise strict JSON parsing. A host can supply the native parser when exact diagnostic wording matters. |
| `WireAdapters.decode_event` | Placeholder for `responses.rs` SSE deserialization. It fails explicitly until a host installs it. Hosts can instead construct `ResponseStreamEvent` values directly, including already-normalized top-level/nested generic errors. |
| `ResponseEventSource` | Owned native asynchronous source with `poll` and `cancel`. `MissingResponseEventSource` yields a missing-adapter error once and then Done. The host must own native I/O resources and honor cancellation. |

HTTP transport, SSE framing and the partial-JSON-repair library belong to other
Rust files; this rank-48 port does not claim those dependencies are connected.
Provider compaction validation, image URL conversion, request token limits,
provider names and HTTP error-category fallback are small executable sibling
adapters included here so source-local behavior can be exercised independently.

## Verification

`scripts/record_open_ai_completion_translation.py` checks the pinned source hash,
records all 37 function mappings and all 29 comments, and rejects incomplete maps.
`scripts/test_openaicompletion.sh` exercises conversion, replay, streaming state,
error precedence, shared ownership and cancellation. Negative compile checks in
`scripts/check_openaicompletion_ownership.py` require the compiler to reject
request reuse, mapper reuse after stream construction, use of the deliberately
unavailable raw Arc getter, and consuming an owner while a direct borrow remains
live. Each rejection must originate at the intended fixture file and line. The
positive control checks borrowed reads and exact Arc counts before and after
consuming an explicit clone. The JSON record includes the actual compiler
revision, executable SHA-256, flags and diagnostics.
