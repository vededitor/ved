# llama.cpp provider, discovery, and settings

Rank 118 translates all 53 production functions and all 72 production comment
entries of `crates/language_models/src/provider/llama_cpp.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` (blob
`09f4824619b0f07447b65ae580fcdbbd26e3d26c`). Exact source locations and V entry
points are in `llamacpp_translation_map.json`. `source_comments.v` retains the
complete production comment ledger; V explanations next to the relevant code
cover the ownership and executor adaptations.

## Discovery and live capabilities

State authentication means a nonempty fetched model list. The provider eagerly
starts discovery, honors the global AI disable setting, and keeps the source's
one active discovery job and one router event stream. Replacing or cancelling a
discovery resolves its previous oneshot receiver successfully, matching sender
cancellation in the source. An explicit task result slot preserves results for
retained observers. Credential loading starts before the already-authenticated
check, ignores missing credentials, logs other load errors, then awaits discovery.
Connection-refused errors anywhere in the external error chain become the
source's connect instruction instead of a generic failure. API-key updates clear
the current list, event stream and progress immediately and trigger rediscovery
when credential storage completes, including its error path.

Single-model discovery queries `/props` once. Router discovery queries only
loaded models, with at most five property requests in flight; listing an unloaded
model cannot trigger a model load. Loaded property failures preserve the source's
conservative tool capability. Unloaded entries use optimistic tools and listing
hints. Context size follows properties, `n_ctx`, training context, then 131072;
a reported zero remains zero. Image hints are combined with property support.
Global and per-model settings override capabilities in source order, and the
shared capability map updates existing handles without removing stale entries.
Filename labels recognize both slash forms and remove only a final `.gguf`.

Router SSE processing records progress without rediscovery, clears a model's
progress and restarts discovery for terminal/list events, logs load failures and
stream errors, and retries a closed/unavailable stream after 5 seconds. Successful
discovery prunes stale progress against the current loading set. An AI-disable
change stops discovery and events; a URL change updates key state, clears cached
discovery/event state and authenticates again. The settings observer's entire
source-local closure is exposed as `State.settings_changed`, so a settings view
that retains the entity can receive changes after its original provider drops.

## Request and provider policy

The local request builder preserves contiguous role merging, assistant-only
thinking accumulation and one-time consumption, optional images, historical tool
calls, tool result IDs, JSON function arguments, and the source's ignored
redacted-thinking/compaction/effort-only content. Custom tool definitions or
custom-input tool calls fail before conversion. Tools are declared only when
supported; empty tools omit tool choice. Temperature and empty stop omission,
streaming/usage flags, and checked output-token conversion to the wire integer
match the source. Trailing thinking without a following assistant message does
not create an extra message.

Provider descriptors retain all source capability flags, stable IDs, telemetry,
sorting by displayed name, and loading labels. Both default-model methods return
None because router requests can load expensive models. Completion refreshes the
model's current configuration and live capabilities, builds the local request,
then calls the external rate-limited mapped stream adapter with actual retained
client and limiter owners.

## Configuration UI

`ConfigurationView` stores the three source text editors and emits a typed
`UiNode` tree with source text, styles, helpers, links and actions. Input setup,
API-key trim/empty handling and clearing before persistence, URL save/reset,
context-window strict unsigned parsing (including an optional plus), empty-value
clearing, settings-file creation policy, connected/disconnected actions,
environment-key disable/tooltip behavior and notification ordering are local.
`SettingsView.open` is a lazy entity factory, preserving source construction time
rather than capturing an old settings snapshot. The external UI renderer maps
typed nodes and actions onto GPUI; it does not choose branches or edit values.

## Ownership and external boundaries

Rust `Arc<RwLock<T>>` uses a real `sync.arc.Arc` of the payload and a concrete
native read/write-lock owner. Read/write guards retain that Arc, hold the native
lock, and return references explicitly tied to the guard lifetime. V's native
rwlock does not poison and V panic aborts; successful locks therefore implement
the source's recovered-guard path. No reference escapes a released lock. Interior
mutation is limited to a held write guard and initialization before an Arc is
shared. Immutable model/settings projections return explicit owned snapshots
where the GPUI borrowed API cannot outlive a lock.

The current unmodified V compiler can omit scope cleanup after a borrow of a
mutable coroutine frame or guard. Guards and completed/cancelled jobs therefore
close their actual resources explicitly and idempotently, with lexical `defer`
for guards. Final Arc release destroys the concrete lock owner and recursively
destroys its payload. The custom destructors call Arc.drop directly or replace
owned fields with empty values: `drop_owned` on an owning field projection in this
compiler may instead clone that projection. Native resource callbacks run on
final ownership release; their fixture strings are freed by their actual owner.
These adaptations retain ownership checking and do not change the compiler.

Async futures and streams are explicit coroutine frames driven by `State.poll`
and typed pending/ready/done native operations. The embedding executor supplies
wake scheduling and a monotonic clock; all source-local transitions, concurrency
bounds, reconnect policy and error handling are implemented in V. `Host` connects
only external services: llama protocol begin/poll/release and entry/property/event
methods, `ApiKeyState` persistence, per-model rate limiting, mapped OpenAI stream
opening, GPUI notification/logging/browser and settings-file updates. Protocol
JSON arguments are already validated canonical JSON supplied by the sibling
serializer; serialization failure remains an explicit typed failure. Native API
key state can retain real Arc-backed SDK allocations. Unconnected adapters return
explicit unavailable errors; they do not synthesize HTTP or credential success.

## Validation

The exact source audit checks all 53 function mappings and all 72 comments.
Eleven focused behavior groups cover model refinement and overrides, labels,
request roles/thinking/images/tools/limits, single and bounded router discovery,
live capabilities, SSE progress/reconnect/disable, replaced-task and authentication
semantics, lazy UI construction and actions, final native resource release,
concurrent shared-lock updates, and unavailable external adapters. Release
counters check that client, credential, limiter, discovery and returned-stream
owners each invoke the corresponding native callback exactly once after their
last scope. A shared payload also drops exactly once after its retained guard, and a cloned
native API-key SDK owner releases exactly once. Arc arrays clone by index to
avoid an unreleased implicit loop-local clone in the current compiler.

Validation uses unmodified V 0.5.2 revision
`369a19248be1d70ae9f36d0c5473496f9df6024f`, through `build/toolchain/v/v`, with
`-ownership -W -gc none -no-parallel -cc gcc`. The shared driver compiles every
production declaration with `-no-skip-unused -shared`, runs behavior tests with
ASan and UBSan, rejects a moved request reuse and a borrowed value escaping its
lock guard at marked lines, and compiles/runs positive clone/retained-cell
controls. Every compiler invocation uses a fresh isolated TMPDIR. Recorded
commands, source fingerprints and outcomes are under
`build/top200_batch_110_165/llamacpp/` and the adjacent validation JSON.
