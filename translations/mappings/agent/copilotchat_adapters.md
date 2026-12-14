# Copilot Chat provider state and transport (rank 158)

Source: `crates/copilot_chat/src/copilot_chat.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`49deceb797d3e52d550d6a5934fe389670313490`. The production scope is lines
1–1321; the trailing inline Rust test module is excluded. The accompanying
translation ledger maps all **62 source functions** and preserves all **23
actual production comments**. Comments inside strings, including URLs, are not
counted as Rust comments.

## Executable V behavior

The module implements enterprise-domain and URL construction; model schema
validation with per-model error recovery; premium pricing, long-context
surcharges, saturating token limits, capability accessors, and default-first
model selection, including Copilot Free's default-only fallback. Model encoding
and request encoding/decoding preserve the source's tagged/untagged JSON
contracts, optional fields, empty tool-list omission, image parts and reasoning
fields. Exact numeric JSON tokens use the existing `chatcompletion.JsonValue`
parser, preserving integers above 2^53 and rejecting fractional tool indices.
`Model.provider_model` converts to the existing `copilotmodel` module without
changing that module's API.

Authentication jobs implement both environment-token names and precedence,
keychain loading, stale-configuration protection, device-code progress,
credential writes, sign-out deletion, cancellation and error state transitions.
The initial model-load failure leaves the authorized state, while a configuration
reload or sign-in failure reports the source's corresponding error state.
Authentication depends on the token's presence, independently of display status.
The configuration-change path reloads credentials rather than re-reading the
environment.

GraphQL discovery constructs its own request and parses its response in V.
Discovery failures fall back to the public endpoint only for non-enterprise
configurations. Successful endpoints are cached and notified. Model requests and
all completion requests construct their headers and wire bodies in V. The chat
stream requires `data: `, skips DONE markers and empty-choice events, and yields
parse/read failures. The Messages stream also accepts `data:`, skips empty
payloads, and preserves deserialize/read error categories. DONE markers are
filtered rather than terminating either stream, matching the source. A
non-streaming completion yields exactly one decoded response. HTTP failure
messages include the source's status/body information.

## Ownership and scheduling

`ChatCell` and native client/credentials handles use actual `sync.arc.Arc` and
`Weak` owners. The state owns ordinary V fields, with a private RAII mutex guard
providing lifetime-bound exclusive access. No owning field uses V `shared`.
`ModelsView` holds the lock while exposing a borrowed model slice, so the view
cannot outlive the state it borrows. Guard cleanup occurs explicitly before any
native callback or awaited operation.

Each `AuthTask` is a unique cancellation owner. The queued `AuthJob` retains a
control Arc and weak entity, and captures exactly the dependencies needed by
its source continuation. Dropping/replacing a task cancels the queued work even
while the job retains its control block. Cancellation is checked after native
waits before state writes. Native task cancellation may interrupt an in-flight
native wait; the V checkpoints prevent a cancelled continuation from resuming
its later writes. Completed task handles still release their native resource.
The scheduler must queue the job for execution after `enqueue_auth` returns.

The mutex is initialized only after its Arc payload has reached its final
address. Scoped unsafe code is restricted to this interior-mutability boundary.
Captured authentication records have idempotent `Drop` implementations that
release an owned Arc payload directly. The ordinary payload receives recursive
destruction of every token, configuration string and native owner. This avoids
cloning a borrowed field inside `drop_owned`; the public authentication-details
accessors return lifetime-bound borrows of that payload. Streams receive the entire owned HTTP response, avoiding a
partial move of its native body owner; dropping a stream releases that response
exactly once. The source's explicitly shared errors retain Arc-backed strings.

## Typed missing-module adapters

`Host` supplies only imported-module operations: environment access, editor
version, GPUI global storage/notification and job enqueueing, native credentials,
OAuth device-code/poll calls, HTTP send/body/line reads, the imported Anthropic
event deserializer, and the imported Responses stream implementation. Every
queued closure's state-machine body remains implemented in V. The Responses
request/event boundary uses the exact JSON value wrapper because that sibling
wire module is not yet translated. `ExternalStream` owns its native stream
handle. Missing operational adapters return explicit dependency errors; passive
notification/logging defaults do nothing. These compile-time placeholders do
not supply a live event loop, network transport or credentials.

## Validation

Validated with **unmodified upstream V 0.5.2**, revision
`ec332e490be962418b1a9fabb43b1f763f8171a1`, using the explicitly built ownership
compiler and a private temporary directory. Production is compiled with:

```text
-ownership -nocache -W -gc none -enable-globals -cc gcc
-no-parallel -no-skip-unused -shared
```

Seven focused behavior groups cover model limits/filtering, exact JSON and wire
round trips, initial load/sign-in/sign-out, configuration cancellation and
enterprise fallback/error behavior, chat stream parsing/vision/error handling,
Messages stream prefixes/error categories, and cancellation during discovery. The same tests pass with
AddressSanitizer and UndefinedBehaviorSanitizer (`detect_leaks=0`,
`halt_on_error=1`). Exact native-release assertions verify client, credentials,
response bodies and queued cancellation owners; these do not rely on leak
sanitizer for ownership correctness.
