# Agent-server store translation

The `agentserverstore` module translates the production section of
`crates/project/src/agent_server_store.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`: lines 1–2,032, including 93 function
bodies, three trait declarations, 123 comments, 46 macro invocations, 79 closure
sites and one separate async block. The trailing test module and the
`is_held_for` test-support helper are excluded, following `top 200.txt`.

The selected-file algorithms execute in V. Missing filesystem, Node, HTTP,
GPUI, RPC, watch, settings-file and executor primitives are explicit typed
contracts in `NativeApi` and `Operation`. Calling an unconfigured operation
returns an error or panics for an infallible primitive. The default host release
is suitable only for a static callback context; a dynamically allocated context
must install `release_host`. Every `NativeApi` callback must be a **capture-free
function pointer**. All owned callback state belongs to the explicit host context
addressed by its ID and is disposed by `release_host`. Owning V closures in
function fields are unsupported because ordinary V FnType field cleanup does not
release their captures; replacing the callback table would not solve that.
Executor jobs are concrete owning structs and are unaffected by this limitation.

## Ownership and resource identity

`AgentServerStore`, `ExternalAgentServer`, command jobs and resolved commands
are owners. Borrowing uses `&` or `mut`. Returning a command transfers its data;
cloning an owning record duplicates its containers and retains each shared native
resource through that resource's custom `clone` method.

`Host` and `Native` hold real `sync.arc.Arc` allocations. `adopt_native` takes one
**already retained** native reference. It does not increment a native reference
count itself. Cloning `Native` shares that reference; the final V owner calls
`release_resource` exactly once. Each independently adopted wrapper must arrive
with its own native strong reference. Every resource retains its host until its
release callback has finished.

A GPUI weak entity is not a weak pointer to a particular V wrapper.
`downgrade_resource` creates a generation-safe native weak token;
`upgrade_resource` atomically verifies the original allocation/generation and
returns an **already retained** native reference, or `none`. A native entity kept
alive by another independently adopted wrapper remains upgradeable. Reuse of an
ID for a new generation must never revive an old token. The final weak-token
owner invokes `release_weak`.

Installation leases share the real native file-lock owner. Keep the returned
`ResolvedAgentServerCommand.installation_leases` alive as long as its agent
process is running. A headless store additionally keeps one shared lease for
every installation resolved for a remote client, because it cannot observe when
that client-launched process exits.

Owned optional resources use zero-or-one arrays. `OptionalString` separately
represents presence and contents, preserving `None` versus `Some("")`.

## Executor contracts

`get_command` captures owned copies of command/registry data, shared services,
and native weak environment/client tokens in a `CommandJob`. The native
`schedule_command` callback takes the job by value and must schedule the V
`run_command` runner immediately on its executor. It returns a task ticket.
`await_command` joins that ticket and returns the actual result. Releasing a
pending `command_task` cancels it and drops its captured job; releasing a
completed task only releases the ticket. An executor must not keep borrowed
pointers into the scheduling call.

Each `request` returning `!Reply` executes one external primitive. Async
primitives resolve their await before returning. An implementation may drive its
native scheduler while doing so, but it must not report a pending
operation as a completed result. It must not reenter an entity with an active
mutable borrow. GPUI/entity operations must resume on their owning application
thread; shared filesystem/HTTP primitives retain their native thread guarantees.
The V runner does all selected-file branching, environment
merging, validation, repair and command construction between these awaits.

`start_default_environment` and `start_remote_command` are synchronous entity
updates that return already owned native task tickets after retaining the tasks'
real captures. The V runner then drops its temporary upgraded entity owner before
calling `await_default_environment` or `await_remote_command`. This preserves the
source's weak-entity lifetime across the subsequent await: only the native task's
own captures may retain the entity. The environment task returns an empty map for
the source's missing environment result. Releasing either task ticket cancels a
pending operation or releases a completed one, including on error paths.

For the headless command RPC, call `begin_get_agent_server_command` while the
store is mutably borrowed, release that borrow, then call
`complete_get_agent_server_command`. Finally reborrow the live store and pass
the resolved command and retained root directory to
`finish_get_agent_server_command`. This matches the source's two separate
`Entity.update` calls around its awaited task. The root defaults to the remote
host's home directory only when the original request omitted it.

`detach_cleanup` consumes a `CleanupJob` and schedules `run_cleanup` in the
background. The job retains its filesystem and host. It must run after the
caller returns and must not block agent launch on recursive directory removal.

`detach_watch_forward` consumes a `WatchForwardJob` and schedules
`run_watch_forward`. The V runner receives once for the version notification,
sends any present version (including an empty string), and exits. Loading status forwards every
received value, including `None`, until the receiver closes. Send failures
propagate to the detached executor's error logger. `create_watch` returns an
owned sender and receiver ticket with initial value `None`.

`delay_shared_notification` consumes its notification, waits one second, then
looks up the corresponding live store and invokes `send_shared_agents`.
It must call `SharedNotification.is_alive()` before accessing the store and
abandon the callback if false. The notification holds a real `arc.Weak` to the
unique store value's lifetime allocation, so reusing a numeric ID cannot revive it. The list is read when the delayed callback runs, not when it is
scheduled. This allows the downstream store to install its RPC handlers first.

Settings `command`, `default_mode`, `default_config_option`, `default_config_options`,
`deref` and favorite-value accessors return independent owning copies, as do
`AgentId.as_ref` and `AgentId.borrow`. The underlying Rust accessors return borrowed
values; this explicit API adaptation lets the V snapshots outlive their original
owner safely. `deref_mut` and `as_any_mut` instead invoke capture-free, nonescaping
callbacks inside the mutable-borrow scope. `ExternalAgentServer.as_any` keeps a
reference to the whole owner, with a negative compile fixture verifying that it
cannot be returned from a local owner. The source writes an explicit named
lifetime, but the pinned V parser erases that annotation; the measured rejection
comes from inferred ownership provenance, not enforcement of the written name.

The initial combined borrowed-return probe reported one correct rejection for
`as_any`. It did not independently establish the status of the other six paths,
because an error can stop later checking. Its report labels those paths
unmeasured. Field-projection APIs use the conservative snapshot/scoped design
above because of the pinned compiler's separately observed field-return risk;
their safety does not depend on interpreting the missing diagnostics as passes.

A later isolated probe did independently establish that the checker accepts
`return &id.value` from a local `AgentId`. It also accepts the address of an owned
`as_ref` snapshot. These accepted probes were never executed; their exact inputs,
output, compiler hash and revision are recorded in
`agent_server_store_field_escape_probe.json`. The snapshot probe's generated C
heap-promotes the local ID and independent string and returns the string address
without destroying either before return. Thus acceptance does not establish a
dangling reference, but the inspected program has no cleanup for those promoted
allocations under `-gc none`.

`AgentId.value` is now private, and callers obtain owning strings through `as_ref`,
`borrow` or `str`, or consume the ID with `agent_id_into_string`. The current gate
checks that the private field is inaccessible, alongside moves, moving a native
owner during a live borrow, and the measured `as_any` local-owner escape. The
historical field probe describes the earlier public-field shape and is excluded
from the passing ownership gate. The module does not depend on rejecting
direct-address returns that V can instead heap-promote.

`get_external_agent` exposes the mutable access as a nonescaping update callback,
because V cannot safely return a pointer into a mutable map. It temporarily
removes the entry and restores it on both success and error. The update callback
must be capture-free and must not retain its mutable borrow; it is invoked
synchronously and is never stored in the agent or store. Callback failures are
returned as independent owned error messages, captured before the entry is
restored, rather than forwarding an opaque error object that could retain a loan.
`as_any_mut` is infallible, matching the source projection.

## Filesystem and installation contracts

File-lock tickets represent actual OS locks. `lock_shared`, `lock_exclusive`
and `try_lock_exclusive` return already owned lock guards. `try_lock_exclusive`
uses `Reply.flag = false` for contention; an error means a filesystem failure,
not contention. `release_resource(.file_lock, id)` unlocks and closes the guard.

The V implementation serializes opening and removing lease files with
`leases.lock`. It takes a shared version lease before checking installation
existence. A cleanup only retires a version after obtaining an exclusive version
lease. It releases the common leases lock before recursively deleting retired
directories. It removes old retired names before retiring new ones, skips active
leases and concurrent newer/equal-mtime installations, and checks an orphan's
version again after acquiring its lock.

`metadata` distinguishes missing entries (`present = false`) from failures.
`mtime_seconds`, `mtime_nanos` and `mtime_before_epoch` retain the native epoch
duration without signed nanosecond truncation; the comparison matches `zedfs.MTime`.
`read_dir` opens a real directory-stream ticket; `read_dir_next` awaits one entry,
returning `Reply.flag = false` at EOF or `Reply.text` for one path. Stream release
closes/cancels it. The V loops interleave each next-entry await with their own
metadata checks and preserve the separate open-error and entry-error contexts.
`is_dir` and `is_file` return false for the same cases as the source `Fs` methods.
Rename uses default `RenameOptions`. Recursive cleanup honors the requested
`recursive` and `ignore_if_not_exists` flags.

The process-wide `npx_mutex_cache` is implemented in V behind a short
`sync.Mutex`. Its key is the installation path, and its shared native mutex owners
have process lifetime, matching the Rust static map. `new_async_mutex` creates a
mutex synchronously; it must not suspend while the cache lock is held.
`lock_async_mutex` awaits it only after the map lock has been released. The
returned `npx_install_mutex` guard unlocks on drop. It stays held through npm
install, incomplete-package detection, one repair installation, executable
resolution and command construction. The cached owner also retains its callback
host for process lifetime.

Archive downloading/extraction and executable resolution are sibling-module
operations. `download_archive` receives the selected archive kind, exact URL,
optional checksum and destination. `download_raw_binary` additionally receives
the validated decoded filename. These callbacks must perform the same checksum
verification and atomic install semantics as `github_releases`; the V translation
does not silently skip validation. The V implementation selects explicit registry
checksums first, otherwise checks the matching GitHub release asset's digest.

## URL, path and settings primitives

`parse_url` is the exact `url::Url` boundary. It returns the normalized scheme
and hostname, the still percent-encoded path and whether `path_segments` exists.
It must retain WHATWG normalization, opaque URL handling, dot-segment behavior,
backslash handling and encoded separators. Invalid input returns an error. The
V archive decision uses the original text if parsing fails. GitHub detection
requires HTTPS and `github.com`, preserves empty path segments, decodes the tag
and joined asset segments, and does not decode owner/repository segments.
Percent decoding, UTF-8 checks and filename rejection execute locally in V.

`path_file_name`, `path_parent`, `path_with_file_name` and `path_join` implement
Rust's native `std::path` behavior, including Windows drive/verbatim/UNC prefixes,
root paths, trailing separators and arbitrary native path bytes. Filename bytes
are retained in V strings; `leased_version_dir` explicitly rejects invalid UTF-8
before checking the `.lease` suffix. These operations must not substitute a
lexically simplified POSIX interpretation on Windows.

`read_settings` and `read_registry` return owned snapshots. Registry refresh can
notify later; it does not make unavailable agents appear in the current snapshot.
`update_settings_file` receives the extension ID and the V
`migrate_agent_server_settings` transform. It must apply that transform to the
current settings inside its atomic update operation, so concurrent edits are not
lost. `expand_tilde` implements `shellexpand::tilde` for custom command paths.

External serde/schemars integration must retain the source wire shape: command
`path` serializes as `command`, omitted `args` defaults to an empty array, `env`
preserves optionality, `AgentId` is a transparent string, and custom/registry
settings retain their source variants, optional modes and option/favorite maps.
`debug_string` and `debug_path` supply Rust's Debug quoting for strings and paths; `should_redact`
uses the upstream redaction rule. The selected Debug implementation filters all
environment values before constructing its output.

## Reproducible records and verification

Regenerate the records from the pinned Rust checkout:

```sh
python3 scripts/record_agent_server_store_translation.py /path/to/zed
python3 scripts/audit_ranks_77_87_99.py /path/to/zed --module agentserverstore
```

The indexed original-comment ledger is accompanied by adapted explanations
beside actual V functions. Source maps include function bodies, trait defaults,
macros, closures, derives and async blocks; they are traceability checks rather
than proof of behavioral equivalence. Behavior and negative ownership tests are
kept separately from the excluded upstream test module.

Build every declaration, run the behavior fixtures, and run the example with:

```sh
V_COMPILER=/path/to/v/v bash scripts/test_agent_server_store.sh
V_COMPILER=/path/to/v/v bash scripts/check_agent_server_store_ownership.sh
```

The behavior suite covers native shared/weak identity, entity-task release order,
archive selection and checksum precedence, installation locks and lease lifetimes,
stale-cache and orphan handling, directory-stream error ordering, NPX keyed mutex
sharing and one-time repair, environment/argument precedence, settings migration,
watch forwarding, delayed store notifications, projection snapshots and missing
executor cleanup. Runtime double-free or sanitizer diagnostics fail the scripts
even if the binary returns zero. Ownership results distinguish four borrow/move
rejections from the separate private-field visibility check and include a valid
owner-transfer, retained-Arc-clone and scoped-borrow control.
