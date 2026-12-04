# OpenAI Responses protocol translation

This module translates rank 207, `crates/open_ai/src/responses.rs`, from Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`, Git blob
`802c7e31b105f09f71651d6cc24d97f0806c05bc`. Production lines 1–1107 contain
17 functions and 25 real Rust comment tokens. The trailing inline tests are
excluded. `openairesponses_translation.json` maps every function and comment;
`source_comments.v` preserves the exact source comments. The translation is
GPL-3.0-or-later, matching the OpenAI integration crate.

## Local implementation

The module implements the request conversions, all request/input/output JSON
shapes, serialization omissions and defaults, strict integer decoding, and every
stream-event variant. It also implements provider-specific compaction validation,
the ordering of leading/provider/generated input items, nested-versus-top-level
stream error precedence, the HTTP routes and request headers, response/error
classification, SSE filtering, and synthesized events for non-streaming responses.
These decisions remain local V code.

The original serde derives are translated into explicit encoders and decoders.
Tagged input values reject unknown variants; the source's output/event catch-all
variants accept unknown tags. Missing fields and explicit JSON null remain
distinct where serde's default behavior requires that distinction. Numeric
identifiers and token counts reject floats, exponents, negative values, and u64
overflow. Opaque provider JSON uses a local `JsonValue`
adapter derived from `chatcompletion/json_value.v`, including its preservation of large integer and non-integer tokens.

`ResponseInputItem`, `ResponseOutputItem`, and `StreamEvent` use an enum tag with
typed payload fields. Only the selected payload participates in wire encoding.
This is an explicit representation of the Rust enums. Request types and stream
events remain owning, move-only values. Types with a Rust Clone derive expose
corresponding clone behavior. The source's Copy context-management enum remains
copyable; scalar-only non-Copy request/usage structures retain ownership markers.

## Native and sibling adapters

`HttpClient` owns a `Resource` and exposes a `Host` containing typed native
operations. `Resource.release` is the actual release/cancellation callback; its
idempotent Drop calls it exactly once for a nonzero handle. Zero represents an
empty adapter handle.

| Adapter | Imported responsibility |
| --- | --- |
| `Host.validate` | The HTTP builder's URI/header validation and optional URI host extraction. The ordered header entries include the two local headers followed by custom headers. |
| `Host.start_send` | Consume the constructed HTTP request and create an owned native send future. |
| `Host.poll_send` | Poll that future, returning pending or one owned `HttpResponse`. |
| `Host.poll_body` | Poll the imported UTF-8 `read_to_string` operation. Native partial-read state stays in the body handle; a completed result contains the full text. |
| `Host.poll_line` | Poll the imported buffered UTF-8 line iterator. Completed lines have the line terminator removed, as in Rust's `lines()`. |
| `Host.log_error` | The imported logging backend. |

Unlinked transport adapters return explicit errors. A linked transport must
validate header values, preserve builder/header-map semantics, report malformed
UTF-8 through its read errors, and release its pending I/O state when its resource
is dropped. The fixture transport records requests and implements controlled
pending, failure, completion and cancellation paths.

The imported `Role`, `ServiceTier`, `ReasoningEffort`, and `ToolChoice` enums are
typed sibling adapters with their pinned wire spellings, including `required`
for ToolChoice::Any and `default` for ServiceTier::Default. The imported provider
identifier and opaque compaction state are represented by owned identifier,
format and payload strings. Provider identity comparisons happen locally before
any foreign compaction payload is parsed.

## Ownership and asynchronous API

`compact_response`, `count_input_tokens`, and `stream_response` return a
`ResponseTask['a]`, the explicit continuation of the Rust async function.
`poll()` advances its created/sending/reading/completed states and returns a
pending indication or an owned result/error. The client, provider name, API URL,
API key and custom headers are borrowed for `'a`; the request payload is moved
into the task. No transport call runs until the task is polled. Dropping an
unpolled or suspended task drops its captured request and cancels/releases every
pending native send/body owner.

A successful streaming request transfers the response body into an owned
`ResponseStream`; the stream also owns the provider-name capture. The stream
outlives the borrowed client and advances through `next()`. Each result owns its
event or error. Dropping a stream releases its native body and all remaining
synthesized events. The source's `[DONE]` marker is matched by equality and
filtered; it does not stop later lines. Non-streaming responses synthesize the
same created/in-progress, output-added, conditional delta, output-done, and final
completed/incomplete/failed sequence as the Rust implementation.

`SharedText` is a concrete Drop wrapper around a real
`sync.arc.Arc[openairesponses.TextData]`. Its clones share the allocation;
`get['a]()` returns a lifetime-checked borrow, and `downgrade()` exposes a real
Weak for lifetime verification. Optional/variant storage uses zero-or-one owned
slots where necessary so moves do not duplicate owners. Cleanup helpers consume
mutable owned payloads in place. The standard `@[markused]` attribute keeps
implicit task/client destructors reachable in focused builds; the compiler is
unmodified and ownership checks stay enabled.

Error results retain the owned native/decoder cause as well as the typed
classification and diagnostic fields. HTTP response failures preserve the
status, complete response body and cloned response headers. These error owners
remain live until the receiving result is dropped. An explicit concrete destructor
keeps nested boxed transport causes reachable through recursive interface cleanup.
Diagnostic strings are copied from the error's borrowed message storage before
being retained alongside that cause. API-key trimming uses Rust's Unicode
White_Space characters rather than V's ASCII-only `trim_space`.

## Verification scope

The focused fixtures cover request/input serialization, move conversions and Arc
counts, provider-state validation, strict/default decoding, every stream-event
tag, generic error precedence, non-streaming event ordering, request construction,
pending polls, failure categories, cancellation, native error retention, and
stream/body cleanup. Final compiler and sanitizer results are recorded in the
translation metadata only after the gates run.

This is a protocol/module translation with typed native boundaries. It does not
claim live OpenAI service testing or integration with the complete Zed editor.

The exact-number wire adapter is included locally so the full production build
does not pull in the unrelated chat-completion response decoder. The initial
imported version exposed invalid optional-array cleanup C in that legacy decoder
under this compiler; no compiler or legacy-module change was made.
