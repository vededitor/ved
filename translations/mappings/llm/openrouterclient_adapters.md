# OpenRouter client translation

Source: `crates/open_router/src/open_router.rs`, pinned by the batch 17 manifest.

The port implements role conversion, model defaults and capability discovery,
message-content transitions, request serialization, provider attribution headers,
stream filtering, provider error extraction, and completion-error conversion.
`ApiError.status` is the actual HTTP status; `code_value` remains the provider's
code. Streaming errors therefore retain no HTTP status. Reset timestamps are
converted to relative milliseconds, with the original one-minute fallback for
HTTP 429. The existing common completion interface uses seconds, so that boundary
rounds the retained millisecond delay upwards.

## Native service boundaries

- `openaiclient.HttpClient`, `ResponseFuture`, and `ResponseBody` provide the
  imported HTTP executor. The existing shared transport supplies request building,
  authorization, SSE framing, body ownership, and transport errors.
- `EventDecoder` is the imported `language_model_core` event decoder. It receives
  validated event JSON after OpenRouter-specific error envelopes are handled.
- `openaiclient.CompletionCore` supplies shared error categories and completion
  errors; this module retains code-first, status-fallback classification order.
- Provider routing settings remain validated `openaiclient.JsonValue` values so
  settings fields outside this source are retained when serializing requests.

These interfaces require real implementations; no successful HTTP response is
fabricated. The native application wires its executor and common event decoder.

## Ownership

Requests and response streams own their payloads and move at consuming calls.
Inspection methods and decoders borrow. Stream bodies remain owned after the
HTTP function returns. Reasoning-detail JSON uses the existing `SharedJson`
`sync.arc` handle, preserving shared ownership rather than copying its payload.
Model labels returned as V strings are independent owned copies; `Model.id`
returns a lifetime-bound borrow. API reset timing accepts an injected clock value
for deterministic unit checks while HTTP entry points use the system clock.

## Validation scope

The batch receipt records the exact unmodified V compiler revision, full module
ownership build, behavior groups, rejected request reuse, positive borrowed
access, and ASAN/UBSAN checks. Tests cover defaults, content/cache transitions,
wire omission rules, model-name extraction, reversed effort ordering, attribution
headers, reset fallback, and independent HTTP/provider codes. Live OpenRouter
HTTP and the native event decoder require their external adapters.
