# BM25 edit prediction context

Translation of rank 614, `crates/edit_prediction_context/src/bm25_context.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob `8bfb91ddf00b2ee813b92b54772278ed06af2f08`. All 20 production declarations and the complete production range are mapped. There are no source comment tokens in that range. The three upstream algorithm tests are translated and extended with native-boundary and ownership cases.

## Implemented behavior

The module implements the source-local query builder, twenty-row expansion, first-eight edit-history selection, identifier tokenization, full default Unicode lowercase mapping relevant to those tokens, per-segment deduplication, line splitting, nearby blank-line chunk boundaries, overlap/progress rules, tracked-file parsing, metadata and UTF-8 filtering, term frequencies, index statistics, BM25 scoring, deterministic ranking, three-chunk per-file limits, twelve total chunks, and output ordering. Rust Path ordering is preserved component by component for the normalized relative paths returned by git. Source query weights are path 3, cursor 1, history 2; path terms have frequency weight 2 within each document.

Blank-line boundary ties retain the earliest row. Tokens must contain an alphabetic scalar and have a lowercase UTF-8 length from 2 through 128 bytes. Alphabetic/numeric/case properties use V's Unicode tables. The lowercase implementation includes dotted-capital-I expansion and Greek final sigma; token segments cannot contain the punctuation-only case-ignorable characters. The splitting helpers return independent owned strings in V instead of exposing temporary Rust string slices. This preserves their content and leaves the caller's borrowed input alive.

## Ownership and native adapters

`Query`, `DiskJob`, `Index`, documents, and candidate paths are owned. Passing a query into `disk_job` consumes it; executing the job consumes its query. Index access uses an explicit named lifetime and an owning destructor that releases document and frequency storage, so a document reference cannot outlive its index. The explicit Drop owner is necessary for the current compiler to reject a borrow into an owned array element escaping its enclosing index; that rejection is tested directly. The query builder borrows project, buffer, and history owners and copies the text and paths needed by the background task.

The missing GPUI Entity is represented by a real Arc-backed owner. Clones retain the same identity; final release invokes the native release callback once. `native_entity` is an explicit unsafe native boundary whose callback must be named or noncapturing and valid until final release. `entity` creates a synthetic owner for a test adapter. No source-local borrowed reference is hidden in an erased owning payload.

`ContextApi` supplies GPUI reads and scheduling. Its background operation consumes a `DiskJob` and must execute that job; the indexing algorithm is implemented in `DiskJob.execute`. A native buffer adapter resolves stable text anchors to snapshot points before supplying the `Anchor` values, preserving before/after bias. Valid source entities and history entries must remain readable for the scoped call. `DiskApi` supplies the external `git ls-files -z` command, symlink metadata, UTF-8 file reads, monotonic time, and debug logging. These are typed missing-module boundaries; no real repository is indexed by the tests. Command errors retain the worktree/status/stderr context, and failed background work is logged before returning an empty candidate list.

The V arrays and integer indices are bounded by V's array size; row-range/count inputs correspond to the nonnegative Rust range/count types. Returned file text and command output must be owned. No interface instance is retained by this module beyond its borrowed call.

## Validation

Nine behavior groups cover the source tokenizer/chunker/ranking examples, Unicode and duplicate handling, exact line boundaries, weights, tie order, caps, metadata/UTF-8/error filtering, statistics, history limits, local/remote query filtering, execution and log order, empty-query shortcuts, Arc/Weak lifetime, native final-release counts, and elapsed-duration formatting.

The imported ownership controls reject a consumed query, an escaping document borrow, and native admission without an unsafe block. A positive control demonstrates borrowed index access, moved jobs, shared entity retention, and weak expiration. All production declarations and controls are validated with unmodified upstream V and `-ownership -gc none`; the batch receipt records normal and ASan/UBSan execution. Whole-program leak freedom and native GPUI integration are not claimed.

Blank-line boundaries and trimmed git stderr use the full Rust Unicode whitespace set, including nonbreaking and ideographic spaces; focused regression cases cover both.
