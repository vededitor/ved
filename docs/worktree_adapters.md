# Worktree translation and native adapters

`worktree` translates the production code in Zed's
`crates/worktree/src/worktree.rs` at commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The complete pinned file has 315,980
bytes and 8,482 lines. The inventory contains 304 production bodies, 14 excluded
test-only entries, and 450 production comments. Production occupies lines 1–7915;
the inline test module starts at line 7916. The inventory explicitly checks for
production sections after tests. There is no additional production suffix in
this file.

The exact source SHA-256 is
`255cf2536074853b86fb2bde3b31abc9dfb35697a9676de57c0a65727059e274`.
The source crate declares GPL-3.0-or-later. Translated V files carry that SPDX
identifier; the exact source and license provenance are recorded in
[worktree_upstream.json](worktree_upstream.json). See
[worktree_translation_map.json](worktree_translation_map.json),
[worktree_source_inventory.json](worktree_source_inventory.json), and
[worktree_comment_preservation.json](worktree_comment_preservation.json).

## What executes in V

Snapshot indexing, entry identity reuse, directory traversal, summary counts,
remote update application, work directory queries, Git repository membership,
watcher event classification, symlink alias mapping, ignore precedence, scan
priorities, deferral by depth, file task continuations, RPC response handling,
observer retries, protocol chunk splitting, text streaming, and normalization
are executable V control flow. Native requests are limited to the external
filesystem, watcher, encoding, matcher, callback, and RPC operations.

| Implementation | Responsibility |
| --- | --- |
| `types.v`, `entry.v` | Source enums and DTOs, relative paths, entry conversion, summaries, settings predicates, removed-entry generations. |
| `snapshot.v`, `traversal.v`, `debug.v` | Ordered snapshots, both entry indices, traversal and child cursors, work directory and external-path queries, source Debug helpers. |
| `scanner.v`, `scanner_directory.v`, `scanner_state.v` | Scanner lifecycle, root checks, directory jobs, force loading, entry IDs, repository insertion, diffs and status delivery. |
| `scanner_events.v`, `scanner_ignore.v` | Watch events, symlink aliases, Git metadata filtering, rescans, global/repository ignore updates and stale-generation guards. |
| `git_discovery.v` | Gitfiles, common directories, linked worktrees, ancestor/root repository discovery, Delta inputs, recursive Git watches, exact missing-file classification. |
| `native_paths.v` | Native component parsing, ordering, prefix/suffix/filename handling and native-to-RelPath normalization. |
| `decoding.v` | UTF-8 fast path, fallback choice, reader sequencing, block validation, CR handling, line-ending detection and rope chunk construction. |
| `model.v`, `runtime_types.v`, `runtime.v` | Local/remote worktree state, pending tasks and replies, entity ownership, scan updates, snapshot waiters and task disposal. |
| `operations.v`, `continuations.v` | File/create/remove/restore/copy/expand operations and every continuation after external replies. |
| `observation.v` | Local retry/resume, remote callback forwarding/draining, protocol chunking including deprecated repository status fields. |
| `file.v`, `file_lifetime.v` | Language-file methods, source value equality, shared File lifetime, owning export and context-safe final release. |
| `native.v` | Typed native operations, owning resource wrappers, watcher bridge, Gitignore builder loop, immutable rule matching and ignore stacks. |

`gitstore` supplies existing path-style and Git/protocol DTO definitions through
a one-way import. No existing module is rewritten. `sync.arc` supplies real
atomic reference counting for shared File ownership. This module requires the
repository's ownership-enabled V compiler.

`example_summary()` exercises actual local snapshot/entry production code. It
does not initialize native adapters or report an unperformed filesystem scan.

## Context and scheduling

Keep a single, uniquely owned `WorktreeContext` for a set of worktrees. Logical
IDs are scoped to that context. Constructors return value handles whose reads
resolve through the context. Call `release` for the initial entity ownership
when the owning application entity is dropped. Strong captures have explicit
entity leases; source weak continuations check the entity at the corresponding
upgrade/read/update point.

The host calls `advance(now_ms)` with a real monotonic timestamp. One directory
or ignore-status job runs per executor turn. Queued path refreshes take priority
before the next job. Initial scanning, initial watcher events, containing
repository refresh, deferred watch setup, steady watcher events and periodic
root checks retain their separate continuation stages. Progress checks can
therefore run while the scan queue remains nonempty, and published scan states
are applied before the next directory. The implementation serializes the
source's worker pool in one owner; it preserves the local priority, ordering,
ID allocation, barrier and generation decisions.

Forced expansion/refresh uses its own temporary job queue, restoring the outer
queue afterward. Ignore updates retain their previous snapshot and pending
jobs across turns; foreground refreshes can interleave, and the source scan-ID
checks prevent an old ignore result overwriting a newer entry.

`fs_events` and `global_ignore_changed` deliver actual watcher events. Changes
are coalesced and sorted using native path component ordering. A rescan beneath
an already covered parent promotes the parent event. Partial initial snapshots
retain the source's less precise initial-event change classification.

Filesystem primitives used while scanning are synchronous bridge calls whose
reply is the actual native operation's result. File/RPC/callback work uses the
explicit asynchronous request interface below. An embedding can place the
scanner's turns on a background executor; it must not reenter the same mutable
context concurrently.

## Pending requests and task results

Start an operation through `Worktree`, `LocalWorktree`, `RemoteWorktree` or
`File`. It returns a task ID, sometimes wrapped in an optional result when the
source can decline the operation. A pending task is not successful merely
because a request has been emitted.

1. Consume `take_requests()` and execute each request once through the matching
   native subsystem. Preserve its context and request ID.
2. Deliver the real result through `complete_request(id, NativeReply)`.
   Filesystem/RPC errors populate `failure`; cancellation is explicit. Duplicate,
   unknown and cancelled replies are rejected.
3. Call `advance(now_ms)` to run the local continuation. A reply may cause a
   refresh barrier, snapshot wait, another native call or a terminal result.
4. Inspect with `task(id)` or consume a terminal result with `take_task(id)`.
   `task` clones owned result values; `take_task` removes the canonical result.
   Use `drop_task` to cancel/remove a result that the caller no longer needs.

`poll_native_synchronously()` is an optional pump for filesystem requests only.
It invokes the request's actual captured FS provider. RPC and observer requests
remain pending for their real providers. It continues independent background
reads/copies after the entity has gone away when the Rust future does so.

Task captures own filesystem/client tokens separately from the worktree.
Dropping a worktree closes its scanner/barriers and snapshot subscriptions, but
does not pretend that a captured native future was cancelled. Raw file reads
and remote copying can finish independently; operations that require a weak
entity report its disappearance at their next source upgrade. File loading
acquires the source's strong entity reference after I/O and keeps it while
awaiting refresh. Failure/cancellation drops captured child futures, clears the
parent record before release callbacks, and releases each native capture once.

## Native ownership

Two ownership forms are intentionally explicit.

| Type | Contract |
| --- | --- |
| `NativeLease` | A host-issued `(resource, token, kind)` reference. `retain_native` creates an additional real reference with a fresh nonzero token, the same resource and kind. `release_native` releases that token once. V never fabricates successful retain tokens. |
| `NativeOwner` / `OwnedNativeResource` | An owning object whose `clone()` retains the real native resource and whose host implementation releases its own reference on destruction. `lease()` exposes the live token held by that owner. Missing/invalid ownership fails explicitly. |
| `FsBridge` | Constructors adopt the transferred FS reference. Its custom `clone()` creates an owning retained reference. `LocalWorktree.fs()` therefore returns an independently valid bridge. |
| Exported client | `RemoteWorktree.client()` returns an `OwnedNativeResource` with its own native retain, not a copied token. |
| Matcher/root-handle fields | `IgnoreRule`, `PathMatcher`, and `LocalSnapshot.root_file_handle` own native references. Settings, snapshots, scan states and captured jobs clone those owners. |
| Task/watcher/reader/callback captures | Explicit `NativeLease` tokens have a single canonical owner; local views borrow them. Terminal paths and cancellation release the owner. |

Native retain/clone adapters perform source-equivalent Arc/Entity reference counting; they must not invoke arbitrary application callbacks or mutate the Context. Native drop cleanup can reenter, and final-release guards prevent resurrection/double teardown.

The default bridge reports an unavailable-adapter error. It does not create
files, acknowledge RPCs, declare watcher success or synthesize native metadata.
The source's `NullWatcher` is the explicit no-op watcher used when watching is
intentionally deferred/disabled.

A `File` contains a private `sync.arc.Arc` whose payload owns one strong entity
lease. Cloning a File, LoadedFile, LoadedBinaryFile or task result clones that
Arc. Its final drop appends exactly one release to a mutex-protected queue
identified by a globally unique context identity. The context drains queued
and in-flight releases outside the mutex before mutation, retain and pumping.
Liveness accounts for both queues so native destructor reentrancy cannot
resurrect an entity whose last File owner has gone away. Context shutdown closes
the queue, rejects new work and ignores later stale drops.

Context-dependent File methods validate the owner's context and entity lease;
the same numeric ID in a different context is not the same File. `File.release`
resets only that File's Arc, so sibling clones remain valid. `as_local` and
`file_from_dyn` return owning clones in V; their ownership can outlive the
source borrow safely. File equality compares source fields and entity identity,
excluding Arc/token bookkeeping. Consuming or dropping the canonical task
result is necessary to release the task's own File reference.

## Filesystem and watcher operations

`FsBridge.execute(FsRequest) !FsReply` is the primitive ABI. Requests use a live
resource of the appropriate kind. Errors must preserve the actual native
classification when a helper depends on it.

| Operations | Required result/meaning |
| --- | --- |
| `metadata` | `FsReply.metadata`; `none` means confirmed absence. Permission/transient errors remain errors. Inode, mtime, length, directory/symlink/FIFO and writable flags are actual values. |
| `canonicalize`, `read_link`, `current_path` | Actual `reply.path`. `current_path` uses the owning root file handle. |
| `load_bytes`, `read_dir`, `read_dir_items` | Real bytes or `DirItem` values, including per-entry errors. Recursive-copy enumeration preserves source paths and directory flags. |
| `is_case_sensitive`, `requires_poll_watcher` | Actual volume/filesystem behavior in `reply.flag`. |
| `open_handle` | `reply.owned`, an owning `file_handle` NativeOwner. An ID alone is insufficient. |
| `watch`, `watch_add`, `watch_remove` | Actual watcher registration. `watch` returns a live watcher lease; host forwards watcher batches separately. |
| `create_dir`, `write`, `save`, `remove_file`, `remove_dir`, `trash`, `restore`, `copy_recursive` | Perform the requested operation with its explicit options. Trash returns the actual trash ID; restore returns the actual restored path. `save` applies the requested line-ending convention. |
| `gitignore_builder`, `gitignore_add_line`, `gitignore_build` | Native ignore-library builder operations. V validates the source file, loads text, splits Rust-style lines, propagates each add-line error and releases the builder. Build returns an owning `IgnoreRule`. |
| `sanitized_path`, `sanitized_paths_equal` | Actual Windows `SanitizedPath`/dunce behavior. POSIX component handling is local. Device/reserved/verbatim Windows paths must not be approximated by blindly stripping a prefix. |
| `log_debug`, `log_error` | Preserve the source severity and message. |

The host supplies settings matchers through `PathMatcher.owner`, `match_path`
and the exact `PathMatcherSource` tuples (pattern, normalized path and trailing
separator). Matcher equality uses those source tuples, as upstream does.
Nonempty native glob sets may have an empty source tuple vector; an owning
matcher is still consulted. A completely empty default matcher matches nothing.
`IgnoreRule.match_path` returns zero for no decision, a positive value for an
ignore match and a negative value for an allow match. It uses the native rule
owned by the record. The V ignore stack implements precedence, `.git` directory
handling, global-root rebasing, repository excludes and nested ignore bases.

## Paths and Git discovery

Native paths retain platform semantics. POSIX backslashes are ordinary filename
characters. Windows drive/UNC/device/verbatim prefixes, root components, current
and parent components participate in native ordering and equality. `RelPath`
uses normalized UTF-8 slash-separated components; native conversion handles
`.`/`..`, repeated separators and platform-specific separators in V.

The event path fallback attempts conversion after each prefix candidate:
canonical worktree root, displayed worktree root, then an external symlink
mapping. A failed conversion at the first candidate does not skip the remaining
candidates. External mapping lookup uses the source's ordered predecessor and
ancestor fallback, not byte-string ordering.

Git discovery uses real filesystem operations for Gitfiles, `commondir`, Delta
markers/alternates and existing-prefix canonicalization. Missing files are
classified through `FsIoError`/`FsIoErrorKind`; an actual not-found result is
separate from transient/permission errors. `OptionalValue[T]` preserves the
source distinction between an error, successful absence, and a present value:
V's `!OptionalValue[T]` represents Rust `Result<Option<T>>`, because the compiler
does not support nested `!?T` syntax. A discovery error can retain the known
Delta source when the common directory identity is unchanged; a successful
absence clears it.

## Streaming text

`TextRope` stores owned chunks. `DecodedText.text` is their owned concatenation
at the file API boundary. The underlying rope crate remains external; the
source-local streaming and normalization algorithms execute in `decoding.v`.

`open_sync` returns a live reader/file lease; `read_byte_header` returns the
actual prefix and whether EOF was reached. `decode_header` classifies binary,
BOM and known/unknown encoding. The UTF-8 fast path validates scalar boundaries,
retains incomplete trailing bytes and a possible CR/LF boundary, rejects escape
sequences when required, and yields via `yield_now` between blocks. The block
size is 1 MiB.

For fallback, `rewind` resets the existing reader, `detect_encoding` returns a
real codec decision, and `decoding_reader` creates a distinct live reader lease.
`read` supplies decoded bytes. `reader_encoding` reports the final codec after
BOM overrides. The decoded reader is released before the original file reader.
`encode_text` returns actual encoded bytes for nontrivial saves. Reusable byte
scratch storage keeps CR-heavy normalization linear.

## Observers and protocol

Local observation sends the initial snapshot, then changes, and retries a
rejected callback after the source resume signal. Remote observation remaps the
project ID, forwards protocol updates and stops on rejection. A remote observer
is a detached source task: closing its sender allows its queued updates and
in-flight callback to drain. Context shutdown cancels the detached registry.

The protocol splitter preserves entry updates/removals, legacy repository
status updates/removals, branch summaries and conflict paths. Repository removals
travel in the final chunk; `is_last_update` is true only on the final chunk when
the original update was final. Callback acceptance is supplied by a real
`NativeReply.accepted`, never assumed by the pump.

## Validation boundary

The validation record is [worktree_validation.json](worktree_validation.json).
Formatting, exact source inventory/comment checks and ownership compilation are
separate from runtime integration. An embedding still has to implement these
native operations against its actual filesystem, watcher, encoding, matcher,
RPC and callback APIs. No tests or test-only helpers were translated, created
or run. Native build coordination belongs to the root build record.
