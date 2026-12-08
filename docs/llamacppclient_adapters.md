# llama.cpp client translation

Source: `crates/llama_cpp/src/llama_cpp.rs`, pinned by the batch 17 manifest.

The port implements model and capability contracts, message-content transitions,
request serialization, model listing, properties queries, completion SSE parsing,
and router model-event parsing. Load-stage labels, rounded percentages, terminal
state detection, failure exits, and suppression of incomplete stage-transition
markers follow the Rust source. Router model IDs use URL query encoding.

## Native service boundaries

`HttpClient`, `ResponseFuture`, and `ResponseBody` adapt the imported asynchronous
HTTP executor. A response contains exactly one owned body; opening a stream moves
that body into the returned stream. `ResponseBody.next_line` supplies EOF and
transport errors. `EventDecoder` supplies the `language_model_core` completion
event schema. API error envelopes and model-event decoding are handled locally.

Completion streams accept only `data: ` lines and filter `[DONE]`, matching the
source. Router events accept `data:` with optional following whitespace, ignore
other SSE lines, and ignore individual line-read failures as the Rust
`line.ok()?` filter does. JSON errors remain observable. Implementations must
advance or close a body after a read error, just as a native line stream does.

These are required interfaces, not success-returning placeholder transports.
Live network integration requires a host executor implementing them.

## Ownership

Requests move into HTTP entry points. Pending futures and bodies have owned
lifetimes. Models and event inspection borrow their input. Capability strings and
returned progress snapshots are independent owned V values; the progress snapshot
copies the Rust borrowed view so it cannot outlive referenced event storage.
Optional generation settings retain the distinction between absent and zero
context sizes. Shared imported tool/wire types use the existing OpenAI module.

## Validation scope

The batch receipt records the exact unmodified V compiler revision, full module
ownership build, model/discovery/content/progress behavior tests, a rejected
request reuse, positive borrowed access, and ASAN/UBSAN runs. Native HTTP executor
and completion event decoding are external integration boundaries.
