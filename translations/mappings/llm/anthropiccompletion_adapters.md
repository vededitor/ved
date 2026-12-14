# Anthropic completion conversion and event mapping

Rank 114 translates all 12 production functions and 50 comment entries in
`crates/anthropic/src/completion.rs`, pinned to Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. Exact function locations and V targets
are in `anthropiccompletion_translation_map.json`. Inline source tests are
excluded according to the ranking; production comments remain in
`source_comments.v`.

## Preserved behavior

The request conversion implements model capability and thinking-mode
selection, output-token limits, opt-out modes, text trimming, signed and
redacted thinking, image and tool content, provider-owned encrypted
compaction state, adjacent-role merging, initial/system-update messages,
per-message effort changes and baseline effort, the three prompt cache modes,
long-TTL static prefix placement, tool conversion, tool choice, temperature,
speed and compaction triggers. Unsupported custom tool definitions/calls and
invalid system-update content return errors.

The mapper retains indexed tool/compaction state, emits ordered text,
thinking, signature and usage updates, repairs partial tool JSON through its
external helper, finalizes or reports invalid tool arguments, replaces opaque
encrypted content rather than appending it, distinguishes empty/unfinished
compactions, maps stop/refusal reasons and provider errors, and sums per-
iteration usage with saturation. The compaction collector accepts finalized
replacement context only when the stream reaches Stop; failed compaction,
provider errors, missing context and EOF remain errors.

## Ownership and external services

Provider-state payloads use real `sync.arc.Arc[string]` owners. Backend IDs
must match before encrypted content can round-trip, and a matching backend
with an unsupported format is rejected. All owned requests, wire events,
mappers and streams move. The mapper moves into a lazy `MappedStream`;
`collect_compaction_result` consumes that stream. Read-only settings/content
and provider-state inputs are explicit borrows. A native source can supply
`NativeStream.poll`; the embedding runtime handles async scheduling while the
port preserves lazy poll order and per-input output order.

Sibling protocol types have typed representations in `types.v`. `Host`
provides only helpers from modules outside this source: model capabilities,
JSON repair and parsing, provider error classification and logging. Missing
model/JSON/native callbacks return explicit unavailable errors; missing error
classification produces an `adapter_unavailable` error event. No provider
network transport is fabricated. Fixtures inject only those external helpers;
all request conversion, cache placement, stream state and usage logic remains
in production V code. The JSON fields contain owned JSON text whose validity
is supplied by the protocol/JSON adapters. Image parts carry owned base64 PNG
strings. Serialization into the sibling Anthropic wire request is the
embedding adapter's responsibility.

Optional shared payloads and provider state use explicit presence markers with
zero-or-one owned arrays (`EncryptedContent` and `OptionalProviderState`).
Their custom clone methods retain Arc ownership exactly once, including nested
request/event copies; absent wrappers allocate no shared payload. This replaces
Rust Option representation while preserving its presence/absence semantics.
Other optional owning projections are copied through borrowed-parent value
boundaries before unpacking, avoiding premature parent-field destruction.
Adjacent-message array extension clones owned blocks into the destination,
then releases the consumed source blocks. This retains the source's ownership
and observable behavior with additional copies at those V representation
boundaries. Indexed state lookup returns explicit independent copies before
map mutation/removal. Shared payload copies increment Arc ownership instead
of duplicating the encrypted data.

Focused behavior suites cover ownership/format round-tripping, content
conversion, cache tails and token limits, thinking/effort selection, successful
and failed/malformed compaction streams, incremental/final/invalid tool JSON,
usage saturation, refusal, external error mapping and a retained native stream
that continues lazily after a transport error. Compile-failure fixtures
reject reusing consumed request and mapper values, with paired positive
controls for explicit request cloning and ordinary stream consumption.
