# WebAssembly host translation

This module translates `crates/extension_host/src/wasm_host.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, production lines 1–1034.
The map in `wasmhost_translation.json` inventories all 41 source functions and
42 production comment tokens.

## Existing translations and required native adapters

The extension API version dispatch and generated WIT calls use the existing
`wasmwit` module. The existing `wasmhostv080` module supplies typed host and guest
values, conversions, native `Handle`/`WeakHandle` owners, `Job[T]`, and separate
native versus guest error envelopes. Resource handles are backed by `sync.arc`;
their required native destructor runs when the last owning handle is released.

`Runtime` supplies the missing GPUI, Tokio, Wasmtime, WASI, Moka, and capability
granter entry points. `Filesystem` supplies asynchronous directory creation,
canonicalization, and file opening, plus the source's synchronous file read.
`Paths` supplies native `std::path`, lexical normalization, and `SanitizedPath`
operations. These are required interfaces; no production implementation returns
dummy success, invents guest results, or silently accepts a requested path.

Native path values use `wasmhostv080.NativePath` and retain all path bytes. The
`Paths` implementation must preserve Windows drive, UNC, rooted, and verbatim
path semantics as well as Unix paths. `starts_with` is component-wise, never a
text prefix. `normalize_lexically` must report traversal above the lexical root.
The host's writable-path state machine performs every await, nearest-existing-
ancestor retry, tail restoration, and final extension-directory containment
check locally. Native canonicalization must resolve symlinks and report missing
paths normally; the host deliberately retries every canonicalization error at
the next parent, matching Rust.

The parser adapter owns an `Arc[[]u8]` and provides the ordered results of
`wasmparser::Parser::parse_all`, including validation of nested binaries and
errors after a valid version section. The V parser wrapper inspects every
payload, accepts only a six-byte big-endian version payload, preserves the last
matching section, and returns a version only after reaching the parser's end.

`ExtensionManifest` retains the full native manifest plus the three fields this
source reads. `ExtensionCapability` retains the complete imported capability,
including its constraints. Neither projection discards native sibling fields.
The settings adapter returns owning capability clones. Store construction moves
`StoreOwners` into the native store bridge. Its manifest, host, WASI context,
resource table, and capability granter must remain owned until that store dies.
`table_push` transfers a delegate into the native resource table; guest resource
destruction or table destruction releases it. `set_status_source` mirrors the
V state field into the native store bridge for installation-status WIT methods.

## Executors, queues, and ownership

`CompileWork.run` performs full version parsing followed by component compilation
on the background CPU executor. `Runtime.spawn_compile` owns that work and its
bytes until completion or cancellation. `LoadWork.poll` runs on Tokio and owns
the component, WASI builder, store, bindings, instantiation future, and
initialization future across suspension. It sets both epoch controls to one
tick. Only successful initialization creates the serialized extension worker.

The runtime registers the extension worker on Tokio and the main-thread worker
on the application's main executor. These registrations own weak references;
they must drive `poll` when their queue or current native job wakes. Successful
enqueues call the required `wake_extension_task` or `wake_main_thread_task`
adapter after releasing the inbox lock. Wakes schedule a later executor poll;
they must not recursively poll an executing worker. Unexpected executor exit
calls the weak worker's `cancel` method to close pending reply senders. Native jobs
must register wakes with the current executor and cancel on destruction. The
returned native task handle cancels its executor registration on final drop.
Host/extension owners and accepted call tasks retain the strong worker owners,
so a registration cannot manufacture an independent lifetime for a store.

Both message loops maintain separate synchronized inboxes and execution state.
One call runs to completion before the next starts, including pending native
operations. Each `CallBody[T]`/`MainThreadBody[T]` supplies a consuming-lifetime
`cancel` operation that is safe to call after completion or cancellation. The queue invokes it after completion or cancellation to
release its owned future, and closes its oneshot sender explicitly. This keeps
destruction concrete across the generic interface boundary on upstream V. Enqueueing remains possible while a call is pending. Each typed
oneshot retains an owned result or native failure; dropping a receiver makes a
later send harmless. Executor cancellation destroys senders and produces the
source's contextual canceled-channel error. Main-thread cancellation panics
with the original extension name/id context, matching the Rust invariant.

The language-server wrapper records its status source before polling its body
and clears both the V and native store fields before returning success or
failure. Schema and locator-schema guest errors keep their unprefixed error
behavior; other inner extension errors receive the manifest name/version
context. Outer Wasmtime failures remain outer failures.

`WasmExtension.clone` shares the native task, manifest, path, and worker through
real Arc owners. Dropping **any** extension clone closes the common channel,
as Rust's `close_channel` does, while already accepted messages can drain.
Call tasks also retain the native task while awaiting their reply. Borrowed
native handles and `WasiCtxView['a]` carry explicit apostrophe lifetimes.
Owned optional payloads use zero-or-one arrays where required to move ownership
out of a variant without retaining or double-dropping the original field.

The process-wide engine and compilation cache retain Rust's once-only behavior.
An injected engine registry is available for deterministic tests. The detached
epoch task waits 100 milliseconds before each weak-engine upgrade and exits
when the engine is gone. Cache construction requests a 32 MiB bounded native
LFU/LRU cache, with a saturating key-plus-value weight; get returns owned bytes,
and insertion clones the borrowed key and consumes the supplied value.

## Verification

Tests use deterministic native adapters with actual Arc-owned handles and
typed pending jobs. They exercise version parsing and trailing errors, executor
ordering, WASI preopens, symlink and traversal rejection, status cleanup,
all extension entry points and conversions, channel close/cancel behavior,
main-thread serialization, pending-load cancellation, cache weights and owned
results, and weak epoch-owner expiry. Negative fixtures reject manifest and
payload reuse after move, task reuse after move, and escaping a local native
lease. The imported positive control checks safe cloning, borrowing, version
decoding, and cache weights.

The focused batch validator records the compiler revision, source identity,
file/dependency fingerprints, normal execution, sanitizer execution, and each
exact-line ownership diagnostic. Native engine execution requires integration
implementations of the interfaces above; deterministic adapter tests do not
claim to execute a real Wasmtime runtime.
