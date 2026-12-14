# Debugger session translation and adapter contracts

`debuggersession` translates rank 88, `crates/project/src/debugger/session.rs`, at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The complete 3,381-line file is production: 144 function bodies, three interface declarations, 44 comments, 63 macro sites, 163 closure sites, 16 derive sites and 12 separate async blocks. No trailing test module or per-function test helper is excluded. The project crate license is GPL-3.0-or-later. `debugger_session_upstream.json` records the verified Rust/Cargo Git blob and SHA256 identities; the source inventory and translation map record exact source positions and V symbols.

The module preserves local session, request, breakpoint, thread, variable, history and companion-process orchestration in V. It compiles against typed owning adapters for missing GPUI, DAP command/client, breakpoint store, memory, remote-process, filesystem, network and standard-library primitives. The default native callbacks return explicit missing-adapter errors or panic when a required executor/registry is absent. A missing implementation does not manufacture a successful response. A source-defined ready task, ignored error or no-op remains a deliberate source behavior.

All 44 original comments remain in `source_comments.v`, and each also has a translated comment beside the corresponding V implementation or type. `session.rs:L…` markers associate individual source comments or contiguous source comment blocks with the V explanation. The source recorder rejects missing, duplicate or empty translations and records the exact implementation file and comment line in `debugger_session_comment_preservation.json`.

## Ownership and callback contexts

`Native` owns an actual `sync.arc.Arc[NativeCore]`. Its resource kind and numeric ID identify a native object; the Arc retains that object and invokes its final-release callback exactly once. `WeakNative` is a real Arc weak reference. `retain_native` attaches parent owners inside the existing control block, so an already-created weak reference keeps its original identity. Native final release occurs while the parent callback context is still alive. Parent clones survive until after the shared parent-storage lock is released.

`Host.owners` must contain owners of the state behind the request, poll, enqueue, detach, log and release callbacks. `context_id` alone is insufficient. `static_context` is available only when that context is actually process-static. `validate_host` rejects an ownerless nonstatic Host. `call`/`poll_receiver` retain the Host owners on returned native handles. Producers remain responsible for additional parent dependencies of those handles and for any native owners nested in payload structures they create. Already-assembled local `RunningMode` replies contain handles retained by their factory calls.

`Session` and `Task` are separately reference-counted V aggregates, with weak counterparts. Task continuations normally retain a weak Session target; owning a task therefore does not keep the target Session alive merely to run a callback. Native clients, receivers, command data, process handles and other captures have independent strong owners. The source's owning parent-session captures remain strong where specified. Command wrappers retain immutable command data through their Arc, preserving a concrete type key and complete argument values.

Completed tasks retain their result. `finish_task` clears the receiver, saved request, child task, command, native handle, weak target, argument, process, temporary-path and other continuation captures. A retained completed Task clone does not retain those discarded captures. `TaskCore.host` remains live until the Task itself is dropped because later outcome/log/executor operations still need that context. Pending task destruction clears TaskState before releasing Host owners. An escaped native reply retains its own producer context and can outlive both the Task and Session that produced it.

## Executor contract

`new_task` selects the source executor with `source_executor`, then calls `Host.enqueue(context_id, WeakTask)`. Enqueue must schedule a later executor turn: it must not poll recursively while session/task storage is locked. It retains a weak scheduling reference, upgrades it to an owned Task for a poll, and honors `task_executor`. Pending receivers and child tasks must arrange subsequent wakeups or an equivalent deterministic scheduler drive. `await_child` reads a child's outcome; it does not secretly execute that child on its parent's thread.

`detach_task` transfers a strong Task clone to `Host.detach`. That registry owns detached work through completion and removes completed entries. Keeping finished entries indefinitely would retain their results and callback context. Dropping an un-detached task's last owner cancels its pending owned receivers and children. Native receiver release must implement the corresponding cancellation/resource cleanup rather than complete the operation artificially.

| Continuation | Required scheduling and completion behavior |
| --- | --- |
| Direct DAP request | Background: convert command arguments, await the client request, then convert the response. Command and client captures remain live through the await. |
| Session request callback | Foreground: wait for the direct request, upgrade the Session, then apply the callback. Unsupported commands still run their error callback on a later foreground turn. |
| Cached `fetch` | Foreground response processing is wrapped by the separate background `cache_wait` task. The source callback intentionally returns None; the cached shared completion waits for that callback before retaining its completed result. |
| Optional post-processing | Background `map_optional` waits for the foreground request callback before parsing a size, extracting a memory reference/value, or converting missing completions into the contextual error. |
| Per-path breakpoint update | Foreground continuation around a background DAP child, so breakpoint-store updates run in their source context. Unset/joined-source-breakpoint aggregation runs in background. |
| Initialization | Background `try_join` owns launch/attach and foreground configuration work. The outer foreground continuation waits for that joined result, then marks the running state started and notifies before propagating the joined error. |
| Client response and app quit | Background work retains the client through send/terminate/disconnect completion. |
| Companion discovery | Foreground orchestration owns a separate background directory/version scan and background installer; the source foreground logging continuation remains explicit. |

Request processing keeps the source's distinct `Result` and `Option` behavior. `Outcome.ready` records completion, `ok` records task failure and `present` records the optional response. A missing Session can yield None for request wrappers, an ignored update for unit-returning tasks, or a task error where the source uses `?`. For watchers, a failed DAP request is propagated **before** attempting the Session update; target expiry must not replace that original error. `evaluate_variable_value` accepts `OptU64` and forwards an absent frame unchanged.

## Native request/reply protocol

`Host.request` borrows a typed `Request` during dispatch and returns an owning `Reply`. A callback that retains inputs must clone their owners; borrowed pointers cannot be stored for later polling. A synchronous primitive must return ready/failed and must never return pending. `sync_call` rejects a pending result. An awaited primitive may return pending only with exactly one owned `.receiver` handle. `await_request` retains that receiver and the complete original request, then invokes `Host.poll` on later turns. Ready, failed and stream-end results clear the pending receiver/request captures.

`Reply` keeps complete native payloads. Compact local views expose fields used by this file, and opaque owned encodings preserve additional DAP/JSON fields for their native codecs. Opaque data must not be replaced by a made-up success token or a lossy debug string. Presence wrappers distinguish absent scalar fields from present false/zero. Zero-or-one owner/string arrays distinguish absent values from present empty values.

The `NativeOp` enum is the complete operation inventory. The groups below describe their boundaries and required reply data; each call site supplies the precise argument vector, resource kinds and ordering.

| Native operation group | Required implementation |
| --- | --- |
| `subscribe_breakpoints`, `emit`, `notify` | Attach the missing breakpoint/GPUI services. Subscription carries a weak Session, events own any sender/capture handles, and dispatch obeys the foreground executor contract. |
| `command_supported`, `command_equal`, `command_to_dap`, `command_from_dap` | Implement the pinned sibling `LocalDapCommand` behavior for the concrete type key and complete `Arguments`. Support checks, dynamic equality and conversion must retain source command semantics. |
| `hash_command`, `hash_type`, `hash_string`, `hash_u64`, `hash_i64`, `hash_option_u64` | Feed the real native hasher in the exact source order. A request slot hashes its concrete command, then TypeId. A type key must uniquely identify the source concrete type, not merely a display name. |
| `debug_format`, `value_equal`, `data_context_equal` | Exact Rust Debug or semantic equality for missing standard/DAP types. String/path Debug escaping, native variant names, optional payloads and nested presentation hints remain native leaves; local wrapper field order/indentation stays in V. |
| `channel_unbounded_messages`, `channel_oneshot`, `channel_console`, `channel_terminal` | Return owned sender/receiver endpoints in the expected order. Terminal channel capacity is one. Oneshot delivery remains independently available after a sender is subsequently dropped. |
| `stream_next`, `send_initialized`, `send_console`, `close_sender` | Implement channel/stream readiness and end-of-stream behavior. Pending sends/receives retain their payloads and endpoints. Closing and cancellation follow source semantics. |
| `parent_adapter_client`, `start_client`, `create_child_client`, `reconnect_needed`, `connect_client`, `client_request`, `send_message`, `client_kill` | Genuine DAP client construction, transport and lifetime operations. Client request replies keep their typed responses or errors; starting a child client preserves its parent connection requirements. |
| `all_source_breakpoints`, `source_breakpoints`, `raw_breakpoints`, `mark_verified`, `clear_active_position`, `update_session_breakpoint` | Missing breakpoint-store queries/mutations. Native and source breakpoint sequences must keep their corresponding zip order and complete identity data. |
| `dap_store_options`, `dap_store_notification`, `worktree_path`, `worktree_available` | DAP settings, weak-store/worktree access and notification leaves. Local code decides initialization order, filter defaults and error reporting. |
| `parse_start_debugging`, `parse_run_terminal`, `error_response`, `terminal_response`, `merge_capabilities` | Exact missing DAP/serde payload codecs and capability merge. Preserve absent fields, complete error text and the source's response command spelling. |
| `snapshot_buffer`, `buffer_snapshot`, `anchor_to_utf16`, `buffer_text` | Buffer/snapshot and coordinate primitives, including the source UTF-16 conversion. Snapshots must own any native backing state needed after the callback returns. |
| `background_executor`, all `memory_*` operations | Retained executor and missing memory/page-builder primitives. Local V code controls page iteration, next-request selection calls, known/unknown spans, cache invalidation and recursive continuation scheduling. |
| `path_parts`, `path_equal`, `path_strip_prefix`, `path_join`, `rust_lowercase`, `parse_u64` | Pinned Rust path/Unicode/integer semantics. Paths retain native identity/encoding requirements; lowercase must cover the full Rust Unicode operation. Parsing is not a permissive numeric approximation. |
| `json_decode`, `json_encode`, `json_pretty`, `string_map_order`, `error_map_order`, `u64_set_order` | Exact JSON grammar/value representation and native collection iteration leaves; see below. Local shape validation, field selection, flattening, error aggregation and key membership checks remain in V. |
| `remote_shares_network`, `unused_port`, `url_explicit_port`, `forward_command`, `spawn_forward_process` | Missing remote/network/process leaves. V decides proxy URI, explicit frontend-port forwarding, command arguments and subsequent process ownership. |
| `take_stderr`, `process_status`, `read_line`, `tcp_connect`, `timer`, `http_post` | Owned process/stream/network awaitables. Report real readiness, complete status/error/body values and timers; never substitute an immediate successful result for pending work. |
| `node_binary_path`, `debug_adapters_dir`, `data_dir`, `create_dir_all`, `read_dir`, `read_dir_entries`, `semver_parse`, `semver_compare`, `semver_equal`, `latest_version` | Node runtime, filesystem enumeration and exact semantic-version primitives. V filters invalid entries, selects the last equal maximum and decides reuse versus detached installation. |
| `temp_dir`, `install_latest`, `installed_version`, `rename_path`, `bind_listener`, `listener_port`, `spawn_companion_process` | Genuine temporary directory, package installation, listener and child-process resources. Their handles own native cleanup/cancellation; V retains them across awaits and releases the listener before spawning the companion. |

## JSON, collections and derived behavior

`serialization.v` implements the selected local serde rules. Launch parameters use `serverPort` and `params`; additional object fields are flattened into `other`, with full owned JSON values preserved. The port validates unsigned port width. Kill parameters use `launchId` and retain the supported single-field sequence representation. The native JSON leaf must provide the pinned `serde_json::Value` semantics, exact unsigned-number classification, complete encoded unknown values and object traversal order. Local constructors then apply the source schema rather than delegating the whole source function to an adapter.

Collection iteration is an explicit integration contract. Native HashMap Debug/serialization, path-error maps and child-session HashSet enumeration use the order primitives. A host must implement the pinned collection behavior, including any required native collection state; sorting keys or using V insertion order is not an interchangeable implementation. V checks returned key count/membership where the port exposes those order bridges. Thread/frame IndexMap behavior retains explicit ID sequences, and BTreeMap-backed breakpoint controls use sorted keys. Entry-array caches preserve concrete command equality and the outer type bucket remains present when only its last key is removed.

`derives.v` preserves local Clone/Default/Eq/Ord/Hash/Debug behavior rather than relying on unrelated V formatting. Numeric wrapper comparisons use their source signedness. Optional equality ignores inactive payloads. `CompletionsQuery` hashes query, column, optional line and optional frame ID in source field order. Flattened event variants compare only active payloads. Native data-breakpoint context equality and embedded DAP type equality remain genuine sibling leaves. Debug helpers preserve source wrapper names, field order and compact/pretty structure while native leaves format missing nested types.

## Preserved source decisions and quirks

The translation keeps the source behavior, including deliberate limitations and unusual branches:

- An omitted `allThreadsContinued` means true. Stepping/continuing updates optimistic thread state first; failed responses stop the affected thread and notify. Historic selection is cleared before issuing control commands.
- Fetch is suppressed while no thread is stopped except for the Threads command, while a historic snapshot is selected, and after termination. Duplicate concrete command values share the cached request. Type invalidation and single-key invalidation have distinct bucket behavior.
- Initialization waits for the initialized channel before sending source breakpoints. Exception filters are sent when the source condition requires them, even if the selected list is empty. Exception-breakpoint request failure is intentionally ignored at that stage; configuration-done failure is propagated. Launch/configuration are joined before the foreground started-state update.
- Breakpoint responses zip with source identities and retain only native entries with IDs. Per-path update failures log; bulk failures form a path-error map for source notification formatting. A temporary breakpoint is considered only for its matching path.
- Unsetting breakpoints joins every child and logs failures before completing its unit task. It does not invoke the path-error-map adapter used by bulk source-breakpoint updates.
- The original data-breakpoint toggle calls the exception-breakpoint sender. The source's unavailable boot-time breakpoint propagation remains an explicit unimplemented branch; it is not silently reported as implemented.
- Missing or fake JavaScript separator frames are handled according to the exact source predicate: ID, line and column all zero plus Label presentation hint. Real frames are retained, and stack/scope invalidations and event order are preserved.
- Debugpy `str` values decode only the source's selected escapes. Unknown escapes retain the backslash; a trailing backslash is discarded by the original loop. Other adapters/types retain their values.
- Memory-page success records known bytes, optional unreadable bytes and schedules the next request. A failed read marks its requested size unknown and does **not** recurse in that branch, despite the broader retry-oriented source comment.
- Invalid RunInTerminal arguments intentionally use `StartDebugging::COMMAND` in the error response, then return the source parse error. Valid terminal responses use RunInTerminal and preserve end-of-channel failure behavior.
- Restart coalesces outstanding restart tasks. Unsupported/failed DAP restart falls back to the restart event. Shutdown marks termination and exits thread state before its request, then eventually kills the adapter client.
- Output storage is bounded at 5,000 events and history at ten snapshots. Output tokens use checked subtraction/clamping when selecting retained events; an empty output stream has the source empty result.
- The console-output future propagates failure when its weak Session expires during an update. The DAP message loop ends successfully on the same condition, preserving the source's distinct `?` and `break` branches.
- Companion launch keeps source local/remote checks, explicit URL-port forwarding, ten connection attempts separated by 100ms timers, HTTP success-range checks and console/error propagation. An existing installation is reused while any unequal reported latest version, including a lower version, triggers detached installation. Semantic-version ties select the last encountered maximum. Source WSL metadata remains an acknowledged TODO.

## Port API and performance differences

Borrowed Rust getters become retained owned snapshots or zero-or-one owning aggregates where the pinned V compiler cannot enforce a safe escaping borrow. `state_snapshot`, `session_state`, `as_running`, parent/native getters and result collections clone their values or Arc leases. `update_running` performs replacement while holding the original Session lock; callers cannot retain a mutable pointer into released storage.

These choices add allocations and reference-count operations. The request cache uses entry arrays and concrete native equality, so lookup/invalidation is linear rather than native hash lookup. Snapshot getters may clone substantially more state than the original borrowed view. Output eviction removes the front array element rather than using VecDeque's storage implementation. These are performance and API-shape changes, not permission to omit fields or local state transitions.

## Validation and reproduction

The exhaustive records in `debugger_session_validation.json` and `debugger_session_freeze.json` are the historical baseline from repository commit `7ec13b468aaaa2f751091743de27e119ff982eaa`; their old hashes and counts do not certify the current source. That baseline built all 276 mapped V symbols and passed 14 ordinary/ASan scenarios with 126 native acquisitions and final releases. Current checks, including the new expired-console and unit-unset regressions, are recorded separately in `debugger_session_revalidation.json`. The ownership checker regenerates `debugger_session_ownership_validation.json` only after its six negative controls and executed positive control pass, and records the actual compiler version, path and hash.

The current revalidation passes the complete native module build and all 276 symbol checks, the combined example, all 44 comment translations, 14 ordinary and GCC ASan behavior scenarios with 133 native acquisitions and 133 final releases in each run, and all six negative ownership fixtures. The positive ownership control releases four of four native resources. The full native build uses TCC; the ASan build uses GCC with `-pipe` to limit temporary disk usage. The raw ownership driver does not implement `-version`, so its clean-source build provenance and actual binary hash establish its identity separately from the regular compiler's reported version.

Set `V_COMPILER` to the pinned ownership binary and use a writable `TMPDIR` such as `$PWD/build/tmp`:

```sh
mkdir -p build/debugger_session build/tmp
export TMPDIR="$PWD/build/tmp"
python3 scripts/record_debugger_session_translation.py ../upstream/crates/project/src/debugger/session.rs
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared \
  -path "$PWD|@vlib|@vmodules" -o build/debugger_session/libdebuggersession.so debuggersession
bash scripts/test_debugger_session.sh
bash scripts/check_debugger_session_ownership.sh
bash scripts/sanitize_ranks_88_90_92.sh debuggersession
```

Deterministic adapters test the local code and real ownership; they do not constitute a live debug adapter, remote package installation or browser/process integration test. ASan checks invalid accesses/frees with `-gc none` and `detect_leaks=0:halt_on_error=1`. Native acquisition/final-release counts and callback liveness independently establish resource cleanup. No general heap allocation leak audit is claimed.
