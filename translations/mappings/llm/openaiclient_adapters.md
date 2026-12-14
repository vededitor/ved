# OpenAI client translation (rank 303)

The primary source is `crates/open_ai/src/open_ai.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. All 31 production functions and
59 production comment tokens are mapped. Production spans both lines 1–525
and 744–1409; the intervening inline tests are excluded. `source_comments.v`
retains the source comments independently of V declaration placement.

## Implemented behavior

The port includes all 23 built-in models, the default and fast models, custom
model settings, exact identifiers/display names/token limits, default and
supported reasoning efforts, and every capability predicate. Model metadata
accessors return independent owned strings/arrays where Rust returned borrowed
projections. The underlying decisions and enum values are unchanged.

The request, message, multipart-content, tool-call, function-definition,
response, usage and embedding shapes have concrete V types. The local codecs
preserve required fields, optional null-versus-omitted fields, tagged and
untagged enum representations, the `fast` service-tier alias, custom model
defaults, assistant reasoning metadata and tool-call signatures. Owned JSON
retains full-width integer tokens while normalizing object keys, numeric
representations and strings. Duplicate object keys retain their final value;
known duplicate fields in directly decoded structs are rejected. Shared JSON
compares its contents, including nested values, rather than Arc addresses. Message-content transitions reproduce
the source's Plain/Multipart rules, including conversion to multipart when a
second text part is appended.

The HTTP paths retain serialization/build/send/read/decode error ordering,
the exact URL suffix construction, Unicode API-key trimming, custom headers,
all successful 2xx statuses, provider labels and host fallback. Streaming
framing accepts both `data: ` and `data:`, ignores other lines, distinguishes
`[DONE]` from body EOF, and terminates after the first framing/read error.
Raw JSON framing validates syntax without requiring a representable floating
point value. Completion mapping consumes Done, preserves imported wire-error
classification and logging, and continues after a decoder error as Rust's
`filter_map` does. HTTP error conversion preserves the first Retry-After header,
unsigned-second parsing, envelope/code/type precedence and status fallback.

Embedding preparation serializes borrowed texts and constructs the request
before returning its owning task. `start_send` is invoked during preparation,
as the source calls `HttpClient::send` while constructing the future. Running
the task awaits the pending response, reads its body before checking status,
and then applies the contextual embedding decoder. Dropping the task cancels
and releases its pending response through the native future's destructor.

## Required integration contracts

`HttpClient`, `ResponseFuture` and `ResponseBody` are typed boundaries for the
missing `http_client` and async I/O runtime. `build_request` performs the real
HTTP URI/header validation and sets `HttpRequest.host` using `Uri::host`.
Header vectors preserve order and byte values; the builder applies the source
HTTP library's extra-header rules. `start_send` returns an owning future;
`wait` is the executor's await operation. A response body owns its native
reader. Its `next_line` operation implements `AsyncBufReadExt::lines`, including
line-ending removal, UTF-8 errors and EOF. Its `read_to_string` implements the
corresponding async read operation. Native implementations must retain their
callback context until the future/body is released and must implement Drop.

The non-streaming and stream-start functions are explicit executor entrypoints;
their internal `wait` calls must be awaited by the host runtime. They do not
invent a network client or silently succeed when a service is missing.
The returned framed/completion streams own their response body and provider
name and can outlive the borrowed HTTP client, API URL, key and request.

`CompletionCore` supplies the source's imported `language_model_core`,
`responses::ResponseError` and `completion::response_error_category` operations.
It must implement the exact lenient `ResponseStreamResult` decoder (including
error-envelope precedence and numeric error codes), error-envelope decoding,
provider/HTTP error construction and logging. The complete local ordering of
these calls is implemented in V; no source-local branch is delegated. The
re-exported stream/chunk/content/usage types are concrete typed contracts.
These methods are required, with no permissive default implementation. Tests
use controlled typed adapters to exercise branch and call-order behavior.

## Ownership and validation

The compiler is current, unmodified upstream V 0.5.2 `03b6396`, revision
`03b6396996becea6f8a2d9fbce698aa978dcd54c`. Builds use its explicitly built
`v_ownership`, `-ownership`, `-nocache`, `-gc none`, GCC, `-no-parallel`,
`-W` and `-no-skip-unused`. There are no compiler modifications or ownership
checking exemptions. The source JSON reasoning metadata uses real `sync.arc`
ownership, and its borrowed projection has an explicit apostrophe lifetime.
Requests, interface-backed future/body owners, streams and embedding tasks
move by value. Borrowed inputs are copied only where the source constructs
owned asynchronous state or an independent snapshot.

Behavior tests exercise catalog metadata, codecs, content transitions, HTTP
ordering, SSE framing/termination, error mapping, retained requests, cancellation
and native resource release. Three negative ownership controls cover request
reuse, moved streams and a shared-JSON borrow escaping its owner; one positive
control exercises live borrows and owned transfer. Executed results and
sanitizer outcomes are recorded in the batch validation report referenced by
`openaiclient_translation.json`.
