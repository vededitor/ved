# OpenAI batch API (rank 983)

Pinned source: `crates/open_ai/src/batches.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).

All eight source functions, wire records and serialization behavior are translated. The existing `openaiclient` Request, Response, JsonValue, HTTP-client and error contracts are reused. Creation uses the source endpoint and 24-hour default; absent request metadata is omitted. Response options serialize as JSON null. The raw JSON framing helpers preserve exact integer tokens, positional derived-struct inputs and duplicate-known-field rejection; required fields and numeric ranges are checked. Blank JSONL lines use Rust's Unicode whitespace set, and the first malformed output item fails the entire parse.

Upload retains the multipart purpose/file parts, filename, byte payload, CRLF separators and random hexadecimal WebKit boundary. `upload_request` exposes deterministic framing for tests. API keys use Rust-compatible trimming. HTTP builders, transport futures and response bodies are typed external operations; missing native behavior must fail through the existing adapter. All 2xx statuses use success parsing; other statuses retain provider, body, status and headers in RequestError.

Owned requests, futures, output arrays and response records transfer to their consumers. API URL/key/id inputs borrow strings. Future cleanup is scoped, and raw JSON snapshots own their buffers. No network request is performed by the regression tests.

Tests cover high-u64 round trips, metadata omission, malformed and duplicate fields, JSONL filtering, binary multipart data, request routes, headers and HTTP errors. The original ten comment tokens are retained. Validation is recorded in `docs/top1000_tail20_openaibatches_validation.json`.
