# Extension host proxy translation boundaries

Source: `crates/extension/src/extension_host_proxy.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, lines 1–451, GPL-3.0-or-later.
The source map accounts for all 57 production function declarations/bodies and
13 comment lines. The preserved comments are in `source_comments.v`.

## Implemented behavior

The host stores eight optional, shared proxy registrations. Registering a proxy
replaces the previous registration. Each forwarding call clones the current
registration while holding the lock, releases the lock, and then calls the
service. Reentrant registration from a callback is supported. An in-flight call
retains its selected registration until that call finishes, including an error
return.

Every method retains the upstream no-registration result: void operations do
nothing, theme lists are empty, loading/removal operations succeed, and language
updates reject every supplied registration in input order. `default_global`
inserts once and returns a shared clone; `global` returns a clone or an explicit
not-initialized error where the native GPUI global accessor would fail.

## Missing host services

| Source dependency | V boundary |
| --- | --- |
| Eight `Extension*Proxy` traits | Eight typed callback records, with every source method represented |
| `Task<Result<T>>` and GPUI scheduling | Synchronous result-returning callback boundary; native task scheduling is not connected |
| `App` global storage | Concrete local application owner with the single source global; notifications are available to adapters/tests |
| `Fs`, `Extension`, language registrations, binary status | Typed host records carrying identity/configuration/status fields; native filesystem and extension execution remain external |
| `LanguageModelProviderRegistration` / boxed `FnOnce` | Consumed callback record with an owned payload and callback; `run_registration` consumes it exactly once |
| `SharedString`, language/server names, paths | Owned strings or real `sync.arc.Arc[string]` according to the source parameter |

A registered record whose required callback is absent returns an explicit
`service is not connected` error. This also makes originally void native
operations result-returning in V. The host itself does not fabricate native
theme, language, filesystem, debugger, or model-provider work.

Native callbacks receive ownership of source-owned arguments. Callback adapters
must consume/release those arguments or retain them in their own owners. The
supplied unavailable callbacks release consumed inputs before returning their
error. Borrowed source arguments remain references. The concrete array owners
for shared strings, grammar registrations, and language registrations consume
their elements and release them in `drop`.

## Ownership and synchronization

`ExtensionHostProxy` is a non-Copy owner of an actual `Arc[ProxyState]`, with an
explicit shared clone operation. Proxy records are non-Copy and are consumed by
registration. Each proxy has a retained lifetime handle that allows a native
adapter to associate shared state with the registration and allows final-owner
cleanup to be verified. Concrete drop implementations explicitly release nested
Arc fields and owned array elements, because the current upstream V compiler
does not consistently emit nested generic cleanup automatically. Forwarding
calls explicitly release their temporary snapshot on both success and error;
absent-proxy branches release every consumed input.

The eight Rust `RwLock` slots use one short native mutex in this standalone
translation. Reads and writes therefore serialize across slots, while the
source observable registration/snapshot behavior remains the same. Callbacks
run without the mutex. The mutex is destroyed when the last host owner expires.
This adapter does not yet provide GPUI's executor integration or independently
concurrent reader locks.

## Validation

Focused tests cover all eight proxy families, every absent default and forwarding
method, accepted/rejected language outcomes, the consumed provider callback,
global sharing, replacement, reentrant registration, final-owner expiry, and
disposal of arguments when no proxy is registered. Imported positive and
compile-time rejection fixtures check shared use and moves of registration and
callback owners. Validation uses latest unmodified V 0.5.3 `7f191cf` with
`-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`.
The root batch validation records normal and sanitizer results on frozen bytes.
