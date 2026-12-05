# Extension API 0.8 Wasm host translation

This module translates all **73 production functions** and all **four original
comment tokens** in `crates/extension_host/src/wasm_host/wit/since_v0_8_0.rs`,
top400 rank 351, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The translation map records the
43 data conversions and the 30 linker, resource, HTTP, Node, GitHub, platform,
process, settings and filesystem functions, including their V continuations.
The supported minimum and maximum extension versions both remain 0.8.0.

## Required native boundary

`Host`, `LinkerHost` and `JsonCodec` are required typed contracts. They supply
the unavailable Wasmtime component bindings/resource table, GPUI main-thread
context, imported delegates, HTTP client, Node runtime, capability granter,
filesystem/archive readers, process execution, DAP connection configuration,
GitHub-release client, URL/path parsing and serde JSON implementation. There
are no production default-success implementations. Native code must install
these V host methods in the generated 0.8 component linker. The Rust bindgen
macro is represented by this explicit binding contract; the module does not
embed an independent Wasmtime engine.

All source-local control flow stays in V. For example, the native HTTP adapter
builds a request from the supplied method, ordered headers, body and redirect
policy; V decides which status codes fail, when to read or stream a response,
and how to expose errors. The filesystem adapter provides individual imported
operations; V performs capability checks, creates the working directory,
resolves the writeable destination, requests the download, selects the archive
format and awaits each stage in source order.

Native table lookups validate both the resource identity and its expected
kind. `Resource` is a move-only component resource token with explicit
borrowed/owned mode. The table owns the native allocation, while `Handle`
clones retain that same allocation during suspended operations. Pushing a
response stream transfers its native owner into the table and returns an
owned resource token. Worktree, project and key-value drop methods deliberately
do nothing, preserving their source comments about handing out borrows. Stream
drop also preserves the source's empty body; native component-table lifecycle
remains the responsibility of Wasmtime integration.

## Ownership and asynchronous work

`Handle` and `WeakHandle` use actual `sync.arc.Arc` and `Weak` allocations. Each
`NativeLease` has a required, idempotent release callback. The native WasmState
owner retains its resource table, host services and capability granter; each
host task keeps it alive while suspended. Scoped apostrophe lifetimes bind
`Handle.lease` to its real owner, and ownership fixtures reject both escaped
leases and reused moved owners/futures.

A `Job[T]` owns an imported native future and its typed polling function. The
native future must own all moved arguments/captures and arrange readiness
wakeups. Its release callback cancels unfinished work or retires a completed
future. No borrowed callback environment is retained by V. The scheduler
starts the public operation in its native host-call execution turn, owns the
returned task, polls it after wakeups, and drops it when the guest call is
canceled. GPUI/table updates run under the native context's exclusive update
discipline through `mut Host`.

The continuations retain real response, stream and lock owners across Pending.
`NextChunkTask` waits for the stream mutex, allocates the original 8192-byte
buffer, and holds the guard through the native read. Zero bytes produces an
absent chunk; other reads truncate the buffer before returning it. Releasing
the guard on completion, failure or cancellation unlocks the native stream.
The native read must return a length within the supplied buffer, as required
by Rust AsyncRead. The response converter moves header values into the result
with consuming array transfers before retiring its internal storage.

`LinkerCache` replaces the Rust process-static OnceLock with an explicitly
owned cache guarded by a mutex. Integration supplies one cache for the native
process and initializes the linker only once. Returned Arc owners retain the
actual linker independently of the cache borrow. Cache destruction is
idempotent and drops the cached owner and mutex.

## Error and status fidelity

`Failure` retains the native error's Display and Debug representations and
optional owned native error leases. `CallPoll.trap_errors` retains the original
failure for the native Wasmtime bridge; its `message` is a diagnostic preview.
When converting an outer error, integration consumes the preserved native cause
with its backtrace, or creates the corresponding native message error for a
local V failure. It must not replace a preserved native cause with the preview.
`CallPoll.trap` is the outer Wasmtime error, while `CallPoll.failed` is the
guest-visible inner `Result` error. Imported fallible primitives must preserve
these two native representations; `with_error_context` implements imported
anyhow context formatting for the locally selected context string.
`failure_from` consumes its boxed `IError` with V's `drop_owned` after creating
the returned failure's owned fields. Native causes therefore survive conversion
without leaving an extra owner in the consumed result allocation.

- Resource lookup and invalid worktree relative paths trap.
- Worktree read failures use Display; other inner failures use Debug.
- Invalid HTTP request construction is an inner fetch failure but a
  fetch-stream trap.
- Fetch rejects 4xx and 5xx responses. It accepts 3xx responses. Fetch-stream
  does not add a status rejection.
- NPM capability denial traps before work begins; process and download
  capability denial is an inner error, matching their source blocks.
- Downloads require a 2xx response. Request failures receive the
  `downloading release` context. Zip extraction and executable permission
  failures receive their distinct path-bearing contexts.
- Resolving the executable's writeable path traps; the subsequent permission
  operation reports an inner error.

The shell-environment, which, mutex-lock and main-thread-entry native contracts
must honor their source infallibility where applicable. The common native poll
envelope has a failure alternative to represent failures of the bridge itself;
it must not invent guest-visible failures for an infallible imported operation.

## Data, settings and archive decisions

The conversion code preserves enum alternatives, optional values, ordered
vectors, binary process output and signed exit codes. Environment vectors
converted into maps keep the last duplicate key. Build-template defaults are
the Rust derived `Default` values, which differ from serde missing-field
defaults. `NativePath` owns raw platform path bytes. Conversions that explicitly
request lossy text reproduce replacement of invalid sequences; resolved-task
paths replace backslashes only on Windows. The JSON codec preserves parsing
failures and supplies the imported anyhow context operation. V selects the
exact `Failed to parse settings_schema` context for a context-server schema
failure. The resulting Display contains that context, while Debug and the
owned native cause retain the original parsing failure and backtrace.

Settings run after acquiring the native main-thread context. An invalid
location path becomes no location. Language settings retain the three source
fields; the native tab size is nonzero. LSP settings use the default value when
the optional key is absent or unknown. Context-server settings distinguish
stdio command fields, extension JSON and the source's unsupported HTTP error,
including its intentional `0.6.0` wording. The required serializer implements
the imported 0.8 settings DTO format, including null optional fields. Native
lookups return typed snapshots of imported settings; all category/default and
projection decisions execute locally. Each settings branch constructs and
serializes its payload explicitly. This avoids an upstream nested-match C
emission defect found by the sanitizer regression, without modifying the
compiler.

Download continuations preserve all six formats: uncompressed, gzip,
gzip-tar, zip, bzip2 and bzip2-tar. The tar branches first read the full response
body into owned bytes, then construct the decoder and archive before
extraction. The other formats use their streaming readers. Each imported
decoder/archive owns the reader it receives; each native write/extraction
future retains its destination and reader through Pending.

## Validation scope

The batch validator compiles every production declaration with unmodified
upstream V and `-ownership -no-skip-unused -gc none`, runs the conversion, host
and runtime behavior suites normally and with ASan/UBSan, checks exact-line
ownership rejections and executes an imported positive control. The final batch receipt
records the actual compiler revision, input hashes and executed groups.
Controlled native adapters exercise local state transitions and resource
lifetimes. Running a Wasmtime guest with live editor and filesystem services
still requires the native implementations described above.
