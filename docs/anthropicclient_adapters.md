# Anthropic client protocol, models, and HTTP policy

Rank 165 translates the 39 production functions and 126 production comment entries
of `crates/anthropic/src/anthropic.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The exact function map is
`anthropicclient_translation_map.json`; `source_comments.v` retains the complete
source commentary. The standalone `test_match_window_exceeded` after the inline
test module is a test, not a fortieth production function, and its cases are
preserved in `behavior_test.v`.

## Source-local behavior

The model implementation preserves the exact fast/forced-tool model lists,
plain-version parsing and capability cutoffs, opt-out thinking fallback,
capability-derived thinking modes, supported effort ordering, beta-header
construction, tool-specific request IDs, null token-limit filtering, and
source defaults. Protocol structs represent every request, response, error,
content, event, cache, compaction, thinking, and token-usage variant in the source.
Tagged enums have explicit discriminants and typed payload fields. JSON-valued
payloads hold owned validated JSON text, supplied by the JSON adapter.

Consuming request conversions preserve the fields counted by the tokens route;
compaction disables tools as applicable, adds the user compaction instruction
when the last role is assistant, and installs the 50,000-token trigger. Error
conversion preserves source provider categories, status, retry-after, token
counts, credit-balance detection, and exact prompt-too-long parsing.

The client constructs the source routes and header order, trims the API key,
selects GET/POST, propagates each build/send/read/parse failure at its original
boundary, filters invalid model entries, and extracts independent optional rate
limits. Status 529 takes precedence over Retry-After, which takes precedence
over parsing the error body. Streaming is lazy, recognizes both source `data:`
prefix forms, ignores other lines and `[DONE]`, and yields line-read or JSON
errors without losing subsequent source lines. Native and in-memory response
bodies share the same local stream filter.

## External adapters

`HttpApi.build` and `HttpApi.send` are typed boundaries for the external HTTP
request builder and network transport. The builder owns validation of URI,
header, and method syntax and supplies an optional parsed host. `Codec` exposes
only serde serialization/deserialization and chrono timestamp parsing. Defaults
return explicit unavailable errors. Fixtures inject these dependencies; no
network result or JSON parser success is fabricated in production. The HTTP
body adapter is `BodyResource`, whose read/poll callbacks and destructor are
retained by an actual Arc. The token-count and model-list JSON envelopes are
represented by their typed values after deserialization. JSON serialization
must honor the source serde rename/default/skip rules, recorded in the retained
source comments and represented by the typed variants and optional fields.

`CompletionError` is a typed projection of the external language_model_core
constructors. Source-local Anthropic classification is implemented here;
external generic HTTP-status classification remains represented by the
`http_status` discriminant with provider, status, and raw message intact.
`InputTransformation` is the sibling protocol's opaque validated JSON payload.

## Ownership

Requests, HTTP payloads, and event streams move. All read-only inputs use explicit
borrows. `Model.request_id` and `get_header` return lifetime-bound references to
actual owning objects with Drop. `Model.drop` and `Headers.drop` release their
real strings/arrays; they are not marker owners. `HttpClient` retains a real Arc
transport resource, and native response bodies retain an independent Arc
resource so a returned stream can outlive its client. Resource Drop invokes the
external destructor exactly once. Explicit idempotent body/response/stream cleanup
closes the original owners after projecting a retained body. Native Arc arrays
clone by index so the current compiler cannot introduce an unreleased implicit
loop-local Arc clone. The body destructor explicitly closes each Arc element
before clearing its array, ensuring its generic destructor is also instantiated
when the client is linked alone. Custom string and array destructors destroy original fields,
not cloned projections.

Compaction text uses `SharedText`, a zero-or-one array containing a real Arc of
an owned string. Its clone retains that allocation, including nested event and
request clones. Optional value projections are reconstructed with explicit
cloning where they contain owned fields, rather than returning aliases into a
consumed parent. The plain-version parser returns an owned family substring,
and the count-token conversion and response-body handoffs copy owned fields.
These add allocations compared with Rust's moves/borrowed family slice while
preserving observable source behavior and lifetimes.

## Validation

Validation uses the unmodified V 0.5.2 compiler at
`369a19248be1d70ae9f36d0c5473496f9df6024f` through `build/toolchain/v/v`, with
`-ownership -W -gc none -no-parallel -cc gcc`. The shared batch validator builds
all declarations with `-no-skip-unused -shared`, compiles/runs the behavior suite
with ASan and UBSan (ten behavior groups, including exact final transport/body
release after a returned stream outlives its client), rejects use of a consumed request and an escaping model
reference at marked fixture lines, and runs the positive clone/borrow control.
Each compiler invocation uses an isolated fresh temporary directory. Validation
results and command lines are written under
`build/top200_batch_110_165/anthropicclient/` and its adjacent validation JSON.
