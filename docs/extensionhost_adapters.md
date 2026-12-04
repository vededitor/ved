# Extension host translation

This module translates `crates/extension_host/src/extension_host.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb` (rank 120, Git blob
`9ad9237484414a88c11a0a6bf731ed9849967dd6`). Its 53 production functions are
mapped in `extensionhost_translation_map.json`; all 50 production comments are
preserved in `extensionhost/source_comments.v`, with V ownership and executor
explanations beside the implementation. The source and translation are GPL-3.0-or-later.

## Local behavior

The V implementation contains the suppression list, schema compatibility,
strict semantic-version parsing/comparison, recursive remote dependency closure,
startup-index freshness test, filesystem watcher filtering, debounced serialized
reloads, extension statuses and lookups, API query construction and response
filtering, update selection, installation/upgrades, content-length validation,
staging/rename and fallback paths, developer builds/symlinks, uninstall retries,
index discovery, theme/icon/snippet/language/rules/Wasm registration and removal,
remote retry/backoff/reconnect policy, remote payload preparation and upload, and
plugin language/query loading. Missing sibling services do not implement these
algorithms on the module's behalf.

`ExtensionStore.poll()` advances asynchronous work. `Task.poll()` returns an owned
result when ready. Dropping the last external task handle cancels its queued work
on the next executor poll; dropping the store closes all outstanding operations.
`SharedStore` is a real synchronized reference-counted store for GPUI entity-like
integration. `GlobalStore`, `reload_action`, `project_observed`,
`remote_reconnected`, and `remote_client_released` expose the original observer
callbacks to a host application.

`Runner` is an explicit coroutine transformation. It journals completed native
operations, child tasks, snapshots, notifications, reservations, and other local
state changes. A resume reconstructs pure local values from that journal, without
repeating I/O or events. Multiple file futures start together; pending native
operations stay owned until completion or cancellation. Required language-config
failures cancel pending sibling reads. Reloads run serially with the original
200 ms debounce; an expired timer wins over newly queued reload input. Remote
reconnect signals win over retry timers, index changes do not extend backoff,
backoff caps at 60 seconds, and ten failed attempts wait for a new signal.
The 1-hour remote deadlines poll the operation before the timer.

## Explicit external adapters

`Host.begin` creates a `NativeOperation` for one typed `NativeRequest`.
`NativeOperation.poll` returns pending, a ready `Reply`, or stream completion.
Requests/results carry concrete fields rather than an untyped callback that
replaces a local source function. The native operation owns an actual
`NativeResource`; its release callback closes the external future or handle.
A watch operation can yield several ready event batches followed by pending.
The filesystem watch latency remains 100 ms.

`Host.block_on` borrows a request batch and executes foreground/synchronous sibling
calls. It is used for startup reads, application observer registration, connection
state reads, and synchronous parsers. Synchronous proxy operations submitted to
`begin` must return ready on their first poll, preserving the source function's
synchronous registration phase. A native adapter may clone a borrowed service
only when it needs to retain that service after the call.

| Boundary | Native request kinds / contract |
| --- | --- |
| Filesystem and native paths | load, metadata, directory iteration, create/remove, rename, copy, save, symlink, file checks, watch, directory hash. Directory iteration preserves per-entry failures; metadata includes mtime, directory and symlink flags. Local POSIX/Windows component parsing, joins, roots, prefix stripping, extension replacement, and normalized relative paths are implemented in V. |
| Sibling manifest, language, settings schemas | load/serialize manifest; parse/serialize index; parse language config, optional tasks, semantic token rules and API extension lists. These are Zed/serde/TOML/JSON definitions outside this source. The caller supplies their typed projections. `Manifest.extra_json` retains remaining canonical sibling data used for equality/round-tripping. |
| Manifest methods | `remote_load`, `language_dependencies`, language-server language lists, flattened snippet paths, and optional library/schema fields are typed projections of sibling methods. Query-file arrays represent the ordered, unique source enum set. |
| Networking and archives | API URL builder; HTTP GET with redirect policy, status/headers and owned body resource; body read; gzip+tar unpack. The port retains local status checks, lossy error-body decoding, length validation, staging fallback and rename flags. |
| Native temporary directories and extension build/runtime | temp-directory creation and owner, extension builder, Wasm loader and real Wasm resource owner. A temp-directory release callback must perform/schedule its native cleanup, including the background cleanup used for remote payloads. |
| Extension proxy and settings store | Remove/register languages and grammars; language-server removal futures; themes/icons/snippets; semantic token rules; context servers/debug adapters/locators; current theme reloads. Language registration replies must provide one status per submitted registration and the actually removed language names. Rejected re-additions preserve native-language rules. |
| Remote client / RPC | Connection/path-style reads, sync request, upload directory, install request, reconnect/release subscriptions. The adapter connects the exported observer callbacks. Upload names retain the process id, a process-global relaxed atomic nonce and epoch nanoseconds. |
| Application services | Builder/Wasm initialization, global/action/project observer integration, notifications/events, telemetry and Wasm API compatibility/ranges. Source event ordering and compatibility decisions remain local. |

Default filesystem/HTTP/Wasm/foreground and compatibility adapters return explicit
unavailable errors. They do not report successful installation or fabricate remote
results. Optional logging/event/notification callbacks may be absent. The behavior
suite injects deterministic native fixtures; those fixture callbacks are confined
to `behavior_test.v`, and native count helpers are in `fixture_counts.h`.

## Ownership and cleanup

`Service`, `ExtensionIndexEntry`, `Task`, `SharedStore`, native operations and
remote weak clients use the current standard `sync.arc` owners. The payloads are
real service resources, manifests, outcomes, mutexes and pending operations.
`Drop` closes those resources; it is not an artificial ownership marker. Remote
client state retains a weak client and owns its subscriptions and running task.
The final external task/store owner controls cancellation and cleanup.

Native request/reply batches explicitly own their arrays. The consuming batches
prevent temporary-array storage from retaining service references under the
current compiler's ownership inference. Custom destructors directly drop Arc
fields and real owned arrays/maps/strings, rather than cloning an Arc field into
`drop_owned`. Destructors that can be reached explicitly are idempotent. Returned
error messages and projections are cloned where their enclosing owner is about
to be released. Borrowed accessors use explicit lifetimes tied to the real owner.

The standalone dependency bundle retains actual filesystem, HTTP, proxy, builder,
Wasm host and node-runtime services. Some continuation/loader captures retain that
bundle together, whereas the Rust closure can capture a narrower set of sibling
objects. This can extend those service lifetimes until the continuation/loader is
released; it does not substitute dummy owners or drop live borrowed data. Snapshots
and coroutine replay also allocate owned copies of data Rust may borrow temporarily.

## Validation

Use the latest unmodified V compiler. This batch uses V 0.5.2 at
`23293ee891d89a0355bf73c5c7255b38773e0be7` via `build/toolchain/v/v -ownership`.
No compiler source modifications or downgrade are used. Each invocation gets a
fresh isolated `TMPDIR` to avoid reuse of malformed generic module-cache headers.

```sh
python3 scripts/audit_top200_batch_115_149.py ../zed-upstream --module extensionhost
python3 scripts/validate_top200_batch_115_149.py --module extensionhost --sanitizers
```

The full production gate compiles every declaration with
`-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`.
The focused behavior suite and positive ownership control run natively with ASan
and UBSan. Runtime counters assert exact closure of real service/native-operation,
HTTP-body, temporary-directory, Wasm and subscription owners, in addition to
behavioral assertions. Marked negative fixtures verify moved requests and a borrow
escaping its owning manifest. Machine-readable results and exact source fingerprints
are written by the shared driver under `build/top200_batch_115_149/extensionhost`.
