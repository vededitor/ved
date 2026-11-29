# Buffer and diff adapter contract

This document describes the external-module boundary used by the `git_store.rs`
buffer and diff translation. The V files execute the GitStore and BufferGitState
control flow. Zed's `Buffer`, `BufferDiff`, `ConflictSet`, `DiffBufferList`, native
Git backend, and text encoding implementation remain explicit adapters.

The source map is `git_store_diff_map.json`. It contains 69 production functions
and the explicitly excluded `index_matches_head_for_buffer` test-support helper.
Repository-owned functions call the additional source-local closures in
`diff_store_bridge.v`; those closures are part of their existing function map
entries, not additional source functions.

## Ownership and continuation rules

Owning text, maps, arrays, snapshots, and continuation records implement V's
`IClone`. Persistent snapshots are explicitly cloned; readonly accessors borrow
their receiver. Nullable fields on mutable continuation records are read through
readonly borrows so checking a captured value cannot consume it between awaits.
Build and tests use `v -ownership`; no unsafe ownership escape is used.

Native entity IDs have the lifetime represented by their cached `alive` flag.
The host must retain the actual entities captured by an outstanding request or
continuation, as Zed's task captures retain strong entities. Weak cached handles
are accepted only when the corresponding entity remains alive. Replacing a
recalculation or conflict task emits `task.cancel`; an older reply is never
applied to the replacement continuation.

`HostRequest` contains a request ID and typed JSON payload. Supplying a request
does not claim native work succeeded. The host supplies a `HostReply` through
`GitContext.complete`. A reply contains either typed JSON, `failure`, or
`cancelled`. `HostEffect` represents a native mutation or callback subscription
whose source API has no asynchronously awaited result.

## Native request payloads

| Request kind | Input | Successful reply |
| --- | --- | --- |
| `git.load_revisions` | JSON array of revision strings; repository ID is in the envelope | `RevisionTexts`, whose `OptionalBytes.present` distinguishes missing content from empty content |
| `file_content.decode_git_text` | JSON byte array | `NativeDecodedGitText`, echoing the bytes, decoded text, native binary-content result, and optional decoding error |
| `rpc.open_unstaged_diff` | Project and buffer IDs in the envelope | `RpcUnstagedResponse.staged_text` |
| `rpc.open_uncommitted_diff` | Project and buffer IDs in the envelope | `RpcUncommittedResponse` with numeric mode 0 (shared bases) or 1 (separate bases) |
| `buffer.diff` | `BufferTextDiffInput` | `NativeBufferEditPlan` containing the opaque native edit plan |
| `buffer.snapshot_with_edits` | `BufferEditSnapshotInput` | `NativeEditedBuffer`, containing its native token and exact edited snapshot |
| `buffer_diff.update_diff` | `NativeDiffUpdateInput` | `NativeDiffUpdate`, containing the native update and exact base snapshot |
| `buffer_diff.set_base_text` | `NativeDiffUpdateInput` | `NativeBaseTextSetResult`, containing the completed update and resulting base buffer |
| `buffer_diff.query_hunks_and_base_range` | `HunkQuerySample` input identity | The same sample with the native hunk intersection result and, for a raw query, the index footprint |
| `buffer_diff.compute_uncommitted_index_edits` | `IndexEditsSample` input identity | The same sample containing the native `IndexEditsResult` |
| `buffer_diff.unstage_staged_hunks` | `IndexEditsSample` input identity | The same sample containing the native index edits |
| `conflict_set.parse_and_compare` | `ConflictParseInput` | `NativeConflictUpdate` with the parsed snapshot and changed range |
| `executor.yield` | Buffer ID in the envelope | Any successful reply after returning control to the event loop |

`NativeDecodedGitText.is_binary` is the result of Zed's native binary-content
check on the decoded text, not a guessed property of the input byte encoding.
The original `file_content::decode_text` includes BOM handling and encoding
detection. These algorithms are intentionally not approximated with a UTF-8
cast. `decode_git_text` validates the input identity, propagates the native
decoder failure, and applies the source's binary-file rejection.

`NativeDiffUpdate.changed_range` must describe the actual native change when the
update is installed into its captured diff. It supplies the value returned by
the unstaged `set_snapshot_with_secondary` call, which is subsequently forwarded
to the uncommitted diff. It is not synthesized from line counts or hunk bounds.
The adapter must invalidate a response if its native snapshot identity is no
longer the one captured by the request.

## Native effects and subscriptions

The translation emits effects for read-only buffer creation, file metadata
updates, language registry/language assignment, `BufferDiff` creation and
secondary linking, fast-forwarding an edited buffer, installing diff snapshots,
setting/clearing optimistic hunks, and whole-file pending markers. The payloads
are the native method arguments; the adapter must execute the corresponding
native implementation.

`buffer_diff.set_pending_hunks` deliberately retains the exact call rather than
overwriting the cached hunk array. Zed's merge and suppression behavior lives in
the other module. Clearing all pending hunks is represented both in the native
effect and the local snapshot cache.

Display-diff creation and `set_diff_base` use `DisplayDiffBuffers`. The native
callback updates `base_oids` and `status_entries`. A present `base_oids` entry
with `OptionalText.present == false` means the file was added since the base.
`status_entries` preserves complete `StatusEntry` values, including total,
staged, and unstaged diff statistics. File-list changes invoke
`GitStore.display_diff_file_list_changed`. Conflict-set changes use the native
subscription and emit `git_store.conflicts_updated`.

## Source-local polling

Repository integrations start loading with `load_revision_groups_for_state` and
`load_diff_bases_for_state`, capturing the backend ID and remote client/project
IDs. Retries keep those identities even if a repository is reinitialized. The
shorter helpers are useful for standalone hosts whose native routing is already
fixed by repository ID.

The host or store runtime resumes operations using the corresponding methods:

- `finish_revision_groups`, `finish_diff_base_loads`, `finish_decode_git_text`,
  and `finish_decode_commit_diff` advance native revision and decoding awaits.
- `GitStore.finish_open_diff` and `finish_open_conflict_set` complete shared open
  requests. Failed OID opens remove their loading entry so a later call retries.
- `BufferGitState.advance_recalculation` and `advance_conflict_parse` advance
  captured tasks; `GitStore.finish_recalculate_buffer_diffs` joins all requested
  recalculations and conflict watchers.
- `GitStore.finish_display_diff_refresh` completes default-branch lookup and
  ignores a superseded refresh.
- `GitStore.finish_hunk_operations` resumes `GitDiffOperations.stage/unstage`
  callbacks after native queries complete. `finish_native_diff_query` validates
  echoed diff ID, snapshot ID, buffer version, range, and selection before
  accepting the returned sample. Direct `stage_hunks` and `unstage_*` callers
  can likewise complete a native query and replay their original call.
- `GitStore.finish_index_writes` observes errors and clears optimistic state.
  Successful write counters are updated by the held serial Repository job
  through `set_index_written`, before that job releases its ordering position.

Each hunk action obtains all required native query answers before changing the
optimistic patch. A missing answer produces `Pending` and leaves the patch,
pending hunks, and operation counter unchanged.

Recalculation and conflict-parse failures clear the active continuation, retain
its error, and settle outstanding waiters. Later polling does not repeat the
failed native operation; starting a new task clears its retained failure. If a
buffer's Git state is released while an open or recalculation group is waiting,
its closed receiver is treated as settled, matching the source's ignored
receiver-closure result.

## Preserved ordering and state distinctions

The optimistic index patch is a sorted collection of replacements against the
unchanged I0 index snapshot. Touching endpoints count as overlapping. Applying
the patch works backwards through UTF-8 byte ranges, so earlier offsets remain
valid. `none` means deleting the index entry; a present empty patch means keeping
the I0 text. A subsequent partial edit can replace a pending deletion.

Index/head equality is represented by allocation identity separately from text
equality. `SetBoth` shares that identity; independently loaded equal strings do
not. CRLF and lone CR normalize to LF, matching the pinned `text::LineEnding`
implementation. Shared identity allows the uncommitted update to reuse the
unstaged update while retargeting its native base snapshot.

Recalculation captures the last completed index-write count. It prepares edited
index and head snapshots, calculates unstaged/staged/uncommitted updates, and
updates OID diffs before checking whether user hunk operations have quiesced.
If the current operation count exceeds the captured completed-write count, the
task preserves I0, optimistic edits, and change flags. Otherwise it clears the
patch, fast-forwards the staged buffers first, installs unstaged state, forwards
the unstaged changed range to uncommitted state, yields, then clears change flags
and releases recalculation watchers.

Whole-file staging marks pending hunks and increments each affected buffer's
counter while its Repository job is held. A successful write records those
captured counts. A failed whole-file write clears pending hunks but preserves
the partial optimistic index patch. A failed partial index write clears both
the patch and pending hunks and emits the index-write error event.

The revision loader excludes newline-containing revision groups from the
combined `git cat-file` batch. A multi-group batch failure retries each group in
order, then installs separately loaded newline-group results at their original
positions. A single-group failure is not retried. An unreadable staged index
entry is treated as missing; a committed read or actual decoding error fails.
Commit-diff decoding retains old/new presence for binary files so added, deleted,
and modified statuses remain correct even when textual decoding fails.
