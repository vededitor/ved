# Git store translation and external adapters

## Source and scope

`gitstore` translates rank 9 in `top 200.txt`: Zed's
[`crates/project/src/git_store.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/git_store.rs).
The pinned file contains 548,039 bytes and 14,193 lines. Its inline test module
occupies lines 11,862–13,863; production code resumes afterward. All 386
production function entries are mapped, including `compute_snapshot` and the
four final status conversion helpers. Six test/test-support helpers and the
inline Rust tests are excluded. All 304 comments outside the inline test module
are retained exactly in `gitstore/source_comments.v`, indexed by physical source
line and sequence. Adapted comments explain the V implementation beside its
logic.

`scripts/source_inventory.py --include-production-suffix PATH` inventories this
layout without discarding the production suffix. Its default behavior remains
unchanged for previous ports. `scripts/check_translation.py` requires every
source entry exactly once, verifies mapped V declarations, and verifies every
comment against its ledger. Declaration coverage does not by itself prove
behavioral equivalence.

## Ownership and execution

Build with the compiler pinned in `docs/toolchain.json`:

```sh
v -ownership -enable-globals -nocache -check -shared gitstore
v -ownership -enable-globals -nocache -no-parallel -shared -o build/libgitstore.so gitstore
V_COMPILER=/absolute/path/to/v ./scripts/test_gitstore.sh
```

The constructor rejects compilation without ownership checking. Owning
snapshots, strings, arrays, maps and suspended operations implement `IClone`.
Read-only accessors borrow their receiver; persisted or independently retained
values use explicit clones. IDs represent native entities and channels; an ID
does not assert that an external operation has completed. C-generation commands use `-no-parallel`. The larger source graph also requires
the already-recorded compiler runtime allocator fix in
`scripts/toolchain/v-prealloc-map-rehash.patch`; follow the explicit bootstrap
in the main README and `docs/toolchain.json`. The patch changes map metadata
allocation in the compiler process, not ownership analysis. Target ownership
checking stays on.

`GitContext` is the integration boundary. Populate its worktree and buffer
snapshots, and keep them current as native events arrive. `GitStore.local` or
`GitStore.remote` creates the corresponding store. `GitStore.init` returns all
58 ordered RPC registrations, and the named `handle_*` methods dispatch to the
translated handlers.

A `HostRequest` records an operation that needs an actual external result. Its
`id` identifies the continuation; the envelope carries repository, buffer,
worktree, project, client, backend or filesystem identity as applicable. Its
JSON payload is a concrete type named by the operation's implementation.
Complete it with `HostReply{payload: ...}`, `HostReply{failure: ...}`, or
`HostReply{cancelled: true}`. Use `GitStore.complete_request` to deliver a reply
and advance immediately, or `GitContext.complete` followed by `GitStore.advance`
when delivering several independent completions together.

`Pending[T].value == none` means the operation is still suspended. A present
value is completion, including a domain value that itself contains an optional
field. Missing native results never become successful empty results. A
`HostEffect` represents a source operation without an awaited result, such as
an entity mutation, notification, cancellation, subscription or paint-independent
buffer update. The embedder executes these effects against the real host.

The runtime advances source-local continuations until immediate work is
exhausted. It routes repository events, held store callbacks, diff work, RPCs,
streams and downstream sends. Repository and GitStore snapshots returned by
read-only accessors are owning snapshots, not mutable native entity aliases.

## External services and placeholders

The requested missing-module placeholders are explicit typed contracts for
unported services. They let the module compile while retaining control flow and
errors until those services supply results.

| External service | Contract in this port |
| --- | --- |
| GPUI entities, tasks, subscriptions and notifications | Owned state plus stable identities, `HostRequest`/`HostEffect`, stored continuations and event queues |
| Native Git repository and process execution | `git.*` and `process.*` requests; `RepositoryRequest` inputs and `RepositoryResult` outputs, with operation-specific fields |
| Filesystem and project environment | `fs.*` and environment requests, explicit filesystem identity, captured paths and errors |
| RPC client, protobuf framing and split updates | Typed envelopes, ordered registration list, request/stream continuations and actual response structures |
| Buffer, text encoding, native diff and conflicts | Exact native snapshots and typed requests; see [buffer/diff adapter guide](git_store_diff_adapter.md) |
| Hosting provider registry, URL/TOML parsing and filesystem probes | Typed `CoreResult` or `PathQuery` continuations and explicit provider identity |
| Askpass, encryption and zeroization | Guarded delegate identities, encrypted native handles and explicit crypto/transport operations |

No Git CLI command, filesystem mutation or network send is performed by the
translation merely because a request is issued. The standalone example applies
a supplied remote repository update and prints its translated state; it does
not claim to open a live repository.

## Repository work and captured state

Repository jobs preserve their serial ordering. A queued keyed job can be
superseded by a later queued job with the same key. Its receiver is cancelled;
unkeyed jobs keep their relative position. Active jobs retain their status and
tracked paths until completion. Staging saves matching dirty buffers before
changing the index. The worker holds its position while source-local store
callbacks update pending hunks or written-operation counts.

`StoreContinuation` is an internal bridge between translated Repository and
GitStore methods. It is not a missing-module placeholder. The runtime executes
`prepare_whole_file_index`, `finish_whole_file_index`, `set_index_written`,
diff-base reload preparation/application, active-repository changes, and
permalink construction using the V implementations before resuming the job.

Repository initialization is retained by a key containing store, repository
and worker generation. Reads that captured an older state continue to use that
state if the current worker is respawned. Native request records carry the
captured backend/client identity; a host must not substitute the latest backend
solely by repository ID. Content-addressed reads bypass the serial job queue but
share the store's limit of 16 concurrent reads.

The [repository adapter guide](git_store_repository_adapters.md) details each
native request family, reply fields, source-local callbacks and worker lifetime.

Scans preserve the source's two phases: branch/head/remotes/worktrees first,
then file statuses, diff statistics, merge and stash data. Changed paths are
coalesced by path components; more than 64 distinct scoped paths falls back to
the repository root. Worktree updates belong to the deepest matching repository.
Deep repositories can be parked until settings, an active ancestor, or an opened
buffer causes activation. Repository paths use POSIX components; native paths
use the relevant host/worktree path style.

## Sharing and RPC boundaries

Local downstream updates are serialized. The worker retains the last sent
snapshot and computes an initial or incremental `UpdateRepository` before the
external split/send operation. New repositories send an empty initial snapshot
before their scan so a remote project can select its active repository.
Sharing has a generation: a job captured under an older sharing session cannot
publish its completion into a newly shared session. Unsharing clears retained
shared diffs and drops the local downstream worker.

`RpcEnvelope` retains the sender and optional original sender. Incoming message
fields are represented by `RpcPayload`; name collisions across protobuf
messages are explicit: `options` becomes `push_options` or `commit_options`,
`path` becomes `path` or `project_path`, and the reset/diff discriminators become
`reset_mode` or `diff_mode`. The optional base commit of `GitCreateWorktree`
is `optional_commit`, distinct from the required `commit` strings of other
messages. `RemoveRepository.id` maps to `repository_id`.
The native protobuf adapter performs framing and these field assignments. The
V handlers perform validation, defaults, conditional field decisions, operation
selection, result conversion and error propagation.

Repository methods retain owning `RepositoryRequest` values internally. The
translated `repository_rpc_payload` explicitly selects all outgoing fields into
`RpcPayload`, including optional values and compatibility fallbacks. The native
transport serializes those selected fields into the indicated protobuf message. RPC response records are actual `Rpc*`/`Proto*` response
structures, not fabricated `RepositoryResult` successes. Native `git.*` results
use `RepositoryResult` and are converted locally to outgoing wire responses.

Examples of value contracts:

| Operation | Value consumed by the translated code |
| --- | --- |
| Native `head_sha`, `default_branch`, `load_commit_template_text` | Optional `RepositoryResult.text` |
| Repository `get_remotes`, then native `remote_urls` | Optional branch-specific `git.get_push_remote`/`git.get_branch_remote`, falling back to `git.get_all_remotes`; returned `remotes` precede the `remote_urls` request |
| Native branches/worktrees | `branch_scan` with its optional error, or `worktrees` |
| Native commit details | `commit_details`, retaining SHA, author, message and timestamp |
| Native commit diff | `NativeCommitDiff` followed by translated decode continuations; completed result is `commit_diff` |
| Native blob content | Bytes followed by native text decoding; completed RPC content is a string |
| Worktree creation timestamp | Optional JSON `RpcTimestamp` in `RepositoryResult.payload`, preserving seconds and nanoseconds |
| Archive checkpoint | JSON `RpcCheckpoint` in `RepositoryResult.payload` |
| Native tree diff | JSON `NativeTreeDiff` in `RepositoryResult.payload`; wire status and old OID are converted locally |
| Blame at revision | `RepositoryResult.text` and `blame`; binary-content checks remain explicit |

Opened diffs are retained under the original sender when present. A cached open
can finish immediately; pending native recalculation remains awaited. The
uncommitted wire response distinguishes shared index/head bases (mode 0) from
separate bases (mode 1). Blame waits for the requested version before capturing
its historical text and uses the captured line-ending setting.

Graph streams deliver cached data before live chunks and use chunks of at most
1,000 commits. Search streams accumulate 100 SHAs and flush the tail when the
source channel closes. Commit-data requests ignore invalid OIDs, return already
loaded entries first, then append successful awaited results in request order.
Repeated shared receivers remain readable for every subscriber. The source's
Git diff limit checks byte length and then takes up to 1,000,000 Unicode
characters; it is deliberately not a byte slice.

Askpass resolves the current downstream client when a prompt runs. A request
holds one active cancellation identity, and completion rechecks that the remote
Git operation still exists. The native transport can retain an incoming plaintext password in an opaque
mutable response buffer. The V continuation requests encryption, awaits its
encrypted handle, delivers that handle, then requests response zeroization.
Encryption, decryption and zeroization themselves remain native operations. No secret is embedded in the demo, tests or documentation.

## Verification limits

Focused V regressions supply explicit fixture snapshots and native completions
to exercise translated decisions and continuations. They do not run Zed's
upstream Rust test module or establish compatibility with an unimplemented
native GPUI/Git host. See the [validation record](git_store_validation.md) for
the actual compiler, test and combined-example results.
