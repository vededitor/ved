# Multi-buffer constructor and ownership audit

Source: `crates/multi_buffer/src/multi_buffer.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`.

| Source construction | V construction | Preserved state and dependencies |
| --- | --- | --- |
| `MultiBuffer::new`, lines 1288–1297 | `new_multibuffer` | Writable/read-only capability supplied by caller; headers and deleted hunks enabled; empty buffers, diffs, history and change set. |
| `MultiBuffer::without_headers`, lines 1299–1307 | `multibuffer_without_headers` | Deleted hunks enabled and headers disabled. |
| `MultiBuffer::singleton`, lines 1309–1327 | `singleton_multibuffer` | Native buffer capability; singleton flags; full native point range at sorted path zero; native change registration required. Error cleanup releases partial construction. |
| `MultiBuffer::new_`, lines 1330–1342 | `new_multibuffer_with_snapshot` | Deep-owned supplied snapshot; no implicit native buffer/diff fabrication; fresh canonical owner lease and empty entity registries. |
| `MultiBuffer::clone`, lines 1344–1377 | `MultiBuffer.clone_buffer` | Independent snapshot, history, title and changed IDs; retained native entities; new change-record and observe/subscribe identities. Diff subscriptions follow the source's normal constructor during clone. |
| `DiffState::new`, lines 613–636 | `new_diff_state` without main buffer | Retained native diff identity, weak owner observer, original or extended change range selected on each event. |
| `DiffState::new_inverted`, lines 638–672 | `new_diff_state` with main buffer | Separate strong main-buffer lease in state and weak main-buffer callback capture; event-time upgrade/release. |
| `DiffState::snapshot`, lines 517–523 | `DiffState.snapshot` | Actual supplied native diff/base projection plus optional supplied main-buffer snapshot. |
| `BufferStatus::new`, lines 692–700 | `buffer_status` | Native dirty/deleted/conflict flags, not inferred from text equality. Replacements subtract the old flags before aggregation. |
| `ExcerptRange::new`, lines 952–957 | `excerpt_range` | Context and primary range start identical; later context merging leaves the first primary range unchanged. |
| `ExcerptSummary::min`, lines 977–986 | `excerpt_summary_min` | Minimum path, no path index/anchor, zero counts and zero text summary. |
| Text summary `From` implementations, lines 1026–1060 | `mb_summary_from_text_summary`, `text_summary_from_mb_summary`, `text_summary` | All ten scalar fields preserved; no byte/scalar/UTF-16 conflation. |
| `DimensionPair::from_summary`, lines 1132–1137 | `dimension_pair_from_summary` | Tagged key and present secondary dimension; optional secondary remains absent when source requests key-only seeking. |
| `DiffTransforms::zero`, lines 1205–1212 | `diff_transforms_zero` | Independent zero input/output coordinates with matching dimension tags. |
| `Excerpt::new`, lines 7485–7502 | `new_excerpt` | Path identity, path index, buffer ID, exact context/primary anchors, last native row, native text summary and explicit footer flag. |
| `MultiBufferSnapshot::cursor`, lines 5655–5668 | `MultiBufferSnapshot.cursor` | Borrowed immutable snapshot, unpositioned excerpt/transform cursors and empty cached region. |
| `MultiBufferCursor::build_region`, lines 7358–7445 | `MultiBufferCursor.build_region` | Explicit native main/base identity, range intersection, inserted/deleted status, excerpt index and footer; no fallback native buffer. |
| Snapshot chunk/byte/row iterators | `chunks`, `bytes_in_range`, `reversed_bytes_in_range`, `row_infos` | Borrowed snapshot and independent iterator offsets; footer flags and empty EOF excerpt handled explicitly. |
| `MultiBufferDiffHunk`, lines 3648–3660 | `diff_hunks_in_range` | Native hunk data lifted locally into multibuffer rows/anchors; base bytes, word ranges, excerpt range and secondary status preserved. |
| `DiffTransform::BufferContent` | `DiffTransform{kind: .buffer_content}` | Input/output summary equal; optional inserted-hunk info retained. Adjacent transforms merge only when source hunk identity agrees. |
| `DiffTransform::DeletedHunk` | `DiffTransform{kind: .deleted_hunk}` | Zero excerpt input, real base-text output, hunk identity, byte range and explicit artificial-final-newline flag. |
| Event enum payload construction | `Event` with `EventKind` | Buffer IDs/ranges/path, source, transaction ID, language flag and optional edited entity identity preserved. |
| Native parser/language entities | `File`, `Language`, `LanguageScope`, typed metadata results | Native identities/projections supplied by callbacks. Defaults are explicit missing-adapter failures, not invented query success. |

## Ownership checks

The canonical multibuffer/runtime/wait and continuation states use `Owned`.
Snapshots and owned payload collections use `IClone` or explicit recursive
clones. Scalar coordinate and anchor records retain value semantics. Native
strong handles are unique leases; their weak forms omit the lease. All
registered callbacks keep weak owner identities. Reading a title, snapshot,
optional main buffer or diff-base anchor does not move it out of the owner.

The source's array, range, `Some`, default-summary and struct-update literals
are represented by typed V literals at their corresponding mapped functions.
Default `BufferSnapshot`/`BufferDiffSnapshot` values are type declarations for
host projections, not a production mechanism for satisfying a missing native
query. The example constructs an explicit immutable text fixture and performs
only local snapshot operations.

## Scope boundary

The sibling `anchor.rs`, `path_key.rs`, `transaction.rs`, native `Buffer`,
`buffer_diff`, language parser and UnicodeSegmentation APIs are not additional
ranked source files in this translation. Their required data and typed calling
contracts are represented explicitly. Source-local excerpt, anchor-resolution,
edit, cursor, transform and metadata algorithms execute in this module.
Test-support helpers at source lines 2320–2323, 3232–3459 and 7021–7153 are
excluded. Production code after the last helper block is included through line
8564.
