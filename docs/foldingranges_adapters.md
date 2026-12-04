# LSP folding-range refresh translation

Source: rank 316, `crates/editor/src/folding_ranges.rs`, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All three production functions and their spawned task body are implemented.
The inline Rust test module begins at line 108 and is excluded. All three
production comment tokens are preserved inline and in the indexed comment file.

`Editor` is an owner. Its editor handle and zero-or-one project owner are real
`sync.arc.Arc` allocations. A scheduled `FoldingTask` owns its buffer Arc and
holds `sync.arc.Weak` editor/project handles, so pending work keeps the buffer
alive without keeping a closed editor or project alive. `TaskBatch` and
`FetchRequest` are consumed owners. Query methods borrow, and `handle()` returns
an explicit lifetime-bound borrow of the editor Arc payload. Explicit `drop_owned`
consumption boundaries release temporary upgrades and completed task captures,
including early returns. No raw manual frees,
raw-pointer lifetime substitutes, or disabled ownership checks are used.

## Integration contracts

`EditorHost` supplies the sibling editor's LSP-enabled query, relevant buffer
selection, all-buffer enumeration, language settings, display-map operations,
notifications, and `spawn_lsp_data_tasks` scheduling/cancellation. The callback
consumes the task batch, including empty batches, so existing work can be
cancelled when no buffers remain eligible. Its `for_buffer` and folding-range
kind arguments retain the source's targeted-versus-global scheduling contract.

`TaskHost` supplies the timer, project LSP request creation and completion, and
editor update availability. The task itself enforces wait, weak-project upgrade,
fetch, await, weak-editor upgrade, display-map installation, then notification.
Project update errors and unavailable editor updates silently finish, as in the
source. The temporary project upgrade is released before waiting for the LSP
response. The host must actually wait/suspend at the timer and request callbacks
and run editor/display-map operations on the appropriate application context;
these contracts contain no fake successful default implementation. Methods
use generic host dispatch; the public interfaces document the required methods.
Handles cross host calls as copyable IDs, while actual shared lifetimes remain
owned by the editor and task.

The 50 ms debounce constant is adapted from the pinned sibling `editor.rs`
(blob `f87a5e4ff19c42f454450bce6f82f27019f8b89c`). Window parameters are omitted
because this source does not inspect them. `FoldingRange` retains all LSP payload
fields while the current source only forwards them to the display map.

Ten focused behavior/lifetime groups cover guard order, settings filters,
targeted empty batches, clear/notify/refresh ordering, shared buffer identity,
project/editor expiration, failed updates, full task order, and borrowed handles.
Three negative fixtures require move rejection for editors and task batches and
borrow-escape rejection for an editor handle. Final compiler and validation
results are recorded by the batch validator.
