# ChatGPT subscription authentication and completion provider

Rank 117 translates all 47 production functions and 63 production comment entries
of `crates/openai_subscribed/src/openai_subscribed.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` (blob
`617576efb581b02dc061ff00967c73c1925d546d`). The exact source locations and V entry
points are in `openaisubscribed_translation_map.json`. The complete production
comment ledger is `source_comments.v`; inline Rust tests are excluded from the
production inventory.

## Authentication, tasks, and model discovery

`State` implements the original load, sign-in, cancellation, persistence,
sign-out, token-refresh, and catalog policy. Source async closures are explicit
local coroutine frames, advanced by `State.poll` after an executor/I/O/timer
wake. An operation returning Pending does not block that call. Frames spawned
by a frame run on a later executor turn. The embedding GPUI executor supplies
wake scheduling, and all state transitions, error handling, generation checks,
and task dependencies remain in the V implementation.

Initial credential loading cannot overwrite a newer authentication generation.
Sign-in can be cancelled during authorization and becomes non-cancellable when
persistence starts. Sign-out clears credentials and displayed state before the
separate keychain-delete task. Concurrent expired-token callers join the same
shared refresh; successful refresh checks the captured generation before
persistence, then follows the source's persistence/update ordering. Fatal
400/401/403 refresh errors clear credentials, reset the catalog, display the
expired-session error, and delete stored credentials; other failures retain the
session. Both success and failure clear the in-flight refresh handle.

Catalog refresh applies a result only to its captured catalog generation.
Authentication waits up to 5 seconds; a slower request keeps running as a
retained background job. The request itself times out after 60 seconds from
its start. Both executor bounds use an independent monotonic clock; wall-clock
changes only affect credential expiry, as in the source. Filtering is picker-visible only, sorting is stable by priority,
and an empty visible catalog is an error. Static fallback models, token limits,
reasoning defaults, available effort ordering, image defaults, priority and
ultrafast capability rules, descriptor fields, and speed filtering match the
source.

`SharedTask` contains a real Arc of captured service owners and a synchronized
result slot. A cloned waiter sees the same completion; a completed result can
outlive its State entity. Dropping State resolves pending retained waiters with
an entity-dropped failure and releases its coroutine/I/O resources. The final
Arc release destroys the native read/write lock and all owned captures/results.
A narrow interior-mutation boundary holds that lock throughout result reads and
writes; references never escape it. Unshared cancellation drops its native I/O
owner immediately. Model and state accessors return explicit lifetime-bound
borrows, and requests/coroutine frames/streams move.

## OAuth and transport policy

The callback listener starts before the browser opens. Callback host, preferred
and fallback ports, path, requested scopes, query ordering, PKCE SHA-256 and
base64url encoding, CSRF bytes/hex encoding, callback state validation, token
exchange form encoding, and response error boundaries are implemented locally.
The cryptographic random source defaults to V's system-backed crypto RNG; the
clock defaults to the system clock, with pre-epoch values logged and clamped to
zero. Tests inject deterministic replacements.

JWT payload selection is the middle segment. The port implements strict
unpadded URL-safe base64 validation, including invalid characters, lengths and
nonzero trailing bits. The JSON parser supplies a generic ordered document;
local code chooses a string account ID from the top-level claim, nested auth
claim, or first organization, in that order. Claim email overrides token-response
email, and an ID token is preferred over the access token. The JSON parser does
not pre-extract claims. Form encoding preserves the source's UTF-8 byte and
space/percent rules. Header validation permits the same non-control bytes as
HTTP HeaderValue, omits invalid account/routing values, and duplicates a valid
routing value into both session and thread headers.

## Completion and external adapters

The only fields this source changes before the sibling Responses conversion
are request speed. `LanguageModelRequest.payload_json` carries the complete
remaining sibling request unchanged; its typed converter receives every source
capability argument, including provider ID and support for the None effort.
`ResponseRequest` represents the mutable input, context-management and routing
fields plus an opaque JSON envelope for the remaining wire request. This is a
typed integration boundary, not a replacement request converter. The embedding
adapter connects the existing OpenAI request conversion/protocol serializer.

Compaction clears context management, appends the compaction trigger, obtains
fresh credentials, applies routing headers, and consumes the mapped stream.
Exactly one replacement context is required; later usage replaces earlier
usage, errors propagate, and unrelated events are ignored. Ordinary completion
returns the same lazy mapped stream. The rate-limited opening adapter receives
retained HTTP client and rate-limiter owners; its readiness poll represents the
external limiter/HTTP opening future. Its event poll represents the sibling
OpenAI mapper and background executor. A returned stream owns its actual native
resource and can outlive its opening future.

`Client.build`, native operation begin/poll/release, credential storage,
callback-server/browser, JSON codecs, sibling request conversion, and
rate-limited mapped stream opening are typed external boundaries. Unconnected
adapters return explicit unavailable errors. Operation resources use real Arc
ownership and invoke their supplied native destructor on final release. No live
authentication, stored credential access, network response, or completion is
fabricated by production defaults. JSON schemas retain all source fields;
serializers must apply the source serde representation. Logs and observer
notifications are supplied by Host callbacks.

The port uses explicit copies when projecting optional owning fields from a
borrowed parent or transferring values across a coroutine/result boundary.
Email's optional owned string is represented by a zero-or-one owned array so
State.email can return a checked borrow to stable storage. These choices add
allocations relative to Rust moves while preserving values and lifetime rules.

## Validation

The source audit checks 47 function mappings and all 63 comment entries. Twelve
behavior groups cover models/request filtering, headers/form encoding, stable
catalog ordering, strict JWT decoding/claim precedence, PKCE/callback state,
refresh status classification, load generations, shared refresh completion,
sign-out races, persistence/fatal/transient failures, cancellation boundaries,
background catalog timeouts and stale results, compaction collection, missing
adapters, and shared future results surviving entity destruction. Exact release counters
verify that both completed and pending retained tasks release one native operation
when State closes and both captured services when the final waiter closes.
Custom destructors release the actual Arc fields and owned array fields directly;
completed/cancelled coroutine frames close idempotently. This avoids the current
compiler cloning a field projection passed to `drop_owned` instead of destroying
its original allocation. Immutable strings are freed only by their real owner.

All-declaration native validation uses unmodified V 0.5.2 revision
`369a19248be1d70ae9f36d0c5473496f9df6024f`, with
`-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`.
Behavior and positive ownership controls run with ASan and UBSan. Marked
negative fixtures reject a consumed request reuse and a model reference escaping
its real string owner. Each compiler invocation has a fresh isolated TMPDIR.
The shared validation driver records commands, source fingerprint, and outcomes
under `build/top200_batch_110_165/openaisubscribed/` and the adjacent validation
JSON.
