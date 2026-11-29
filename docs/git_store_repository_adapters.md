# Repository translation and native boundaries

The repository portion of `gitstore` translates 130 production functions from
`crates/project/src/git_store.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The exact function mapping is
`git_store_repository_map.json`. It includes `compute_snapshot` after the Rust
inline test module, the nested commit-reader receive function, and the askpass
and ignore-file helpers outside the Repository implementation.

## Ownership and asynchronous execution

Owning records implement `IClone`. Read accessors borrow Repository/GitContext
and clone retained values explicitly. The implementation does not use unsafe
blocks or disable ownership. Serial jobs own their argument snapshots and
continuations. `Repository.advance` and `finish_operation` progress them only
when actual native results are present. Merely issuing a request never completes
I/O successfully.

A state key contains the store, repository, and worker generation. Shared
repository initialization remains in `GitContext.repository_initializations`
and its resolved state remains in `repository_states`. Captured reads can
therefore finish with an older backend after the serial worker is replaced.
The job worker waits for optional hosting-provider registration, while the
shared repository state itself is already available to independent reads.

The object-read semaphore is represented by the context's store-wide running
counter and limit. `show_commit`, `load_commit_diff`, and `load_blob_content`
bypass the serial queue while sharing the same 16-permit limit across
repositories. Native handles, filesystem identity, transport identity, and the
captured environment are carried with requests. Replacing the worker cancels
queued jobs and outstanding diff-base result senders; it leaves captured shared
state intact.

## Native request/result contract

The integration driver executes queued `HostRequest` values and supplies a
`HostReply` through `GitContext.complete`. `HostReply.failure`, `failure_kind`,
and `cancelled` represent actual outcomes. The result payload for local
repository/backend requests is a JSON `RepositoryResult`. Only the relevant
fields need to be populated:

| Request family | Local result fields |
| --- | --- |
| Directory environment | `flag` records Some/None; `environment` carries the returned map. A present but empty PATH remains distinct from a missing PATH. |
| Git lookup/open | `text` is the optional resolved executable; `id` is the opened backend handle. |
| `git.show` | `commit_details` |
| `git.branches` | `branch_scan` with branches, error, and remote default branch |
| `git.worktrees` | `worktrees` |
| `git.remote_urls` | `remote_urls` map |
| `git.status` | `statuses` containing paths/statuses; the translated snapshot code attaches all three kinds of diff statistics. |
| `git.diff_stat` | `diff_stats` map from repository path to added/deleted counts |
| `git.stash_entries` | `stash` |
| `git.merge_message` | `text` |
| `git.revparse_batch` | `optional_strings`, preserving positional None values for MERGE_HEAD, CHERRY_PICK_HEAD, REBASE_HEAD, REVERT_HEAD, and APPLY_HEAD |
| `git.load_commit` | `payload` containing `NativeCommitDiff`; the translated diff decoder produces the final `CommitDiff`. |
| Blob loading | `bytes`; decoding/binary handling is performed through the translated diff helpers. |
| Blame revision loading | `flag` denotes present contents and `bytes` contains the requested revision; the concurrently issued blame request supplies `blame`. |
| Commit-data reader creation/read | Reader `id`, then `commit_data` |
| Native fetch/push/pull | `remote_output` |
| Index metadata/encoding | `flag` denotes executability; encoder result `bytes` |
| Buffer/language creation | `id`; buffer creation arguments retain the resolved language handle |
| Worktree creation timestamp | `payload` containing a `RpcTimestamp`, or empty/`null` for None |
| Archive checkpoint | `payload` containing `RpcCheckpoint` |
| Native tree diff | `payload` containing `NativeTreeDiff` |
| File history | `payload` preserves the external git module's history result |

Backend behavior, OS processes, filesystem operations, transport, text codecs,
and GPUI/buffer/language operations are explicit external dependencies. The
port does not manufacture their success. Filesystem mutation requests retain
`fs_id`, and byte loaders retain `backend_id`. The path module's cleanup helpers
have their own typed requests/results and continuation identities.

### Remote protocol

Repository `rpc.*` requests carry `RpcPayload`. `repository_rpc_payload`
contains the source's message-field choices: optional commit presence, fetch
and push options, stash mode, reset/diff enum conversions, ref actions,
worktree targets, log options, and the HEAD fallback for merge-base diffs that
include the working tree. The external transport performs protobuf encoding,
network I/O, and decoding into the selected wire response.

Responses use the same `Rpc*` models returned by the translated GitStore RPC
handlers. `repository_remote_result` performs source-local conversions.
Invalid tree paths/Oids are logged and filtered; an invalid commit-diff path
fails the complete operation. Branch/worktree/blame conversions call the
translated model helpers. GetCommitData responses contain `commits`, rather
than a bare array. Remote blob contents are a string, as in the source wire
message.

## Source-local continuations

These operations return to translated GitStore methods rather than being
replaced with native placeholders:

| Continuation | Purpose |
| --- | --- |
| `set_active_repository` | Select this repository and emit the store event. |
| `prepare_whole_file_index` | Mark whole-file staging state and capture operation counts at job execution time. |
| `finish_whole_file_index` | Advance successful write counts, or clear pending hunks after failure. |
| `set_index_written` | Commit a successful hunk write's operation count while the serial job is still held. The outside watcher handles errors only. |
| `reload_diff_bases_prepare` | Capture live buffers and which current index/head bases are needed. |
| `reload_diff_bases_apply` | Apply translated base comparisons to diff state and downstream messages. |
| `build_permalink` | Run the translated store permalink pipeline while retaining the serial job. |

Downstream snapshot effects carry the generation captured when a job was
queued. The store rejects a completed update addressed to an older sharing
generation. This mirrors the lifetime of the captured Rust update sender.

## Graph, reader, and authentication callbacks

`complete_graph_chunk` accepts source/order, generation, data, completion, and
failure. Stale generations cannot change a replacement cache. Empty data chunks
still emit count updates. `complete_remote_graph_chunk` applies the protocol
commit conversion first. A failed native subscriber `try_send` calls
`graph_subscriber_closed`, removing that subscription. Cache invalidation
cancels its native stream. Search callbacks retain a valid prefix before an
invalid SHA ends the stream.

The local commit reader admits parallel reads and waits ten seconds only after
all reads finish, including failed reads. The remote reader batches at most 64
SHAs with a fresh five-millisecond gap timer, prioritizes a ready new batch over
ready responses, and drains in-flight responses before closing. Pending cached
SHAs and shared completion receivers are removed/cancelled when the handler
closes; loaded commit values remain cached.

Askpass guards retain operation lifetime and reject concurrent prompts for the
same operation. A remote delegate captures the store identity, but looks up the
current downstream client when a prompt arrives. With no downstream it returns
immediately. The native transport retains the plaintext AskPassResponse in
mutable secure storage and returns `NativePasswordResponse.response_id`.
`finish_remote_delegate_password` requests `askpass.encrypt_response`, awaits
the native EncryptedPassword handle, attempts delivery, then requests
zeroization of the original response storage. Plaintext is not copied into the
persistent request/effect ledger.

## Focused validation

`repository_focused_test.v` contains 24 tests covering serial coalescing and
held continuations, ordered save failures, shared object-read limits, old state
retention, canceled diff receivers, both snapshot phases, partial remote
updates, ignore-file writes, force-removal ordering, askpass lifetime and
crypto ordering, fetch timers, graph/cache/reader timing, option-aware base
comparisons, captured downstream generations, wire conversions, optional
provider initialization, and failed-worker behavior. Tests supply typed native
replies explicitly. They do not claim to execute Zed's unavailable native
backend, UI, transport, or codecs.
