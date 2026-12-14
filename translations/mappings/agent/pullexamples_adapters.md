# Pull edit-prediction examples: translation and ownership

This module translates rank 172, `crates/edit_prediction_cli/src/pull_examples.rs`,
at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob
`2d3c0652def40dccf5f85824cbffd02d7a7d154d`). The production scope is lines
1–2109. Its translation map covers all 37 source functions, each row-parser
closure, and all 14 real comments. URL substrings in strings are excluded by
the Rust lexer. All six SQL statements are copied without semantic changes
into `pullexamples/sql/`; the source audit compares their complete text against
the pinned Rust `indoc!` literals.

## Local logic retained in V

The module implements all input-prefix parsers; accepted, rejected, requested,
captured, settled and rated query preparation; parameter order; version
filtering; progress messages; environment-variable handling; POST requests;
asynchronous-query polling; gzip partition handling; transient retry
classification and delays; timeout continuation with offset reset and
saturating remaining limits; column matching; row filtering; and every example
builder. Settled/rated queries ignore the minimum capture version exactly as
the source does. Empty input batches do not read environment variables or
start queries.

Response decoding uses the existing exact-token `chatcompletion.JsonValue`
parser. It preserves integers above 2^53, rejects non-integer/out-of-range
`numRows`, distinguishes missing fields from explicit null where the Rust
schema does, and validates UTF-8. Lossy HTTP diagnostics group malformed UTF-8
prefixes as Rust does. String/JSON/bool row accessors preserve each source
branch, including the captured-spec JSON-to-Markdown fallback and the distinct
rated-input parse warning. A partition's returned examples own their cells;
they never borrow an earlier response partition.

Example construction preserves telemetry, rejection reasons, shown state,
ratings, feedback, experiment/environment tags, stored captured-spec fields,
prompt/prediction defaults, expected and rejected patches, cursor markers,
event order and diff row offsets. Byte-range slicing enforces UTF-8 boundaries
where Rust slicing would panic. An invalid settled requested range leaves the
base example intact and logs the warning.

## Ownership and completion boundaries

`Runtime` explicitly clones an actual `sync.arc.Arc[RuntimeResource]`. The
resource's `Drop` releases the native runtime after its last owner. HTTP and
executor callbacks borrow that live runtime for their full completion. The
Rust functions await each request/timer serially; the V functions preserve
that ordering using completion-boundary adapters that may drive a native
async executor on the caller's worker. The native adapter must not return
while it still holds borrowed request/argument references.

`PromptInput` retains immutable cursor-path and excerpt strings through real
Arcs, matching Rust's shared payloads. The `Example` graph owns optional input,
spec, prompt, predictions, JSON fields and strings. Clones create independent
owned containers and retain the shared input Arcs. Returned parser suffixes
are independent strings because ordinary V string slicing owns its storage;
this safely widens the lifetime of the Rust borrowed result.

The response decoder borrows the entire owned response. This avoids a measured
upstream V duplicate-drop case involving an extracted optional error string.
The truncated response preview is also built in a straight-line helper rather
than inside an error-propagation branch, which avoids another generated double
cleanup. These are source-level ownership adaptations; the compiler is not
modified.

Aggregation borrows indexed examples for explicit clones and drops each
consumed temporary batch. This avoids retained implicit loop clones and
omitted loop-local cleanup in current upstream output. A multi-input,
multi-partition regression uses real Weak handles to verify that each prompt
excerpt has exactly one returned owner and disappears when its examples drop.

## Typed external dependencies

`RuntimeApi` contains only imported services: HTTP send/body completion,
background timers, environment access, gzip decompression, progress/logging,
the sibling `Zeta2PromptInput` and `ExampleSpec` deserializers, Markdown spec
decoding, `ZetaFormat.parse`, format-specific excerpt selection, event rendering,
unified diff generation and the default prediction provider. Missing callbacks
return a descriptive dependency error or fail explicitly when invoked. Error
messages from HTTP adapters must retain their cause-chain messages so local
transient/timeout classification sees the same causes as Rust's `anyhow` chain.

The local DTOs retain all fields used by this source and an owned JSON payload
for sibling/future fields. Those adapters must preserve fields rather than
reconstructing truncated input/spec values. ASCII rejection-tag lowercasing is
implemented locally. Non-ASCII lowercasing goes through the explicit full
Unicode callback because V's simple rune lowercasing does not implement Rust's
multi-character/contextual mappings.

Validation is recorded in `pullexamples_translation.json`. The deterministic
fixtures validate the translated control flow, wire decoding, request bodies,
ownership and error paths; they do not contact Snowflake or supply the missing
native editor/runtime services.
