# Vim normal-mode translation

`vimnormal` translates all 23 production functions and every action-handler closure in `crates/vim/src/normal.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The indexed comment ledger retains all 50 production comments, including the action descriptions. `vimnormal_translation_map.json` identifies every source function and the named implementations of the registration closures.

## Implemented behavior

The module implements action registration and dispatch, motion/operator selection, object continuation and surround targets, temporary normal mode, all insertion commands, joins, yanks, status text, both comment toggles, selection preservation, Unicode-aware replacement, Helix deletion/collapse, counted undo/redo, reference navigation, and line undo. Line undo retains the source's consecutive-row deduplication, temporary undo/redo balance, UTF-8 byte-index trimming, and exact prefix/suffix fallback values. A replacement that encounters a saturated right movement aborts the transaction body before any edits and leaves clipping disabled, while the surrounding transaction and operator completion still occur; this matches the source's early return.

## Indentation

`register` also registers the three actions from `crates/vim/src/indent.rs`. The host appends each batch of actions to the registry. For direct actions, `helix_enabled` returns the global setting in `Reply.flag`. The editor keeps Helix ranges selected after indent and outdent. Autoindent always restores cursors.

For operators, `expand_indent_motion` and `expand_indent_object` expand the current selections without scrolling. The host uses the current text layout for motions and preserves selection IDs across expansion and editing. Each `indent_selection` command applies one editor edit in the requested direction, including language-aware indentation for `.auto`. The V code manages counts, transactions, right-biased anchors and cursor restoration.

## External editor and GPUI boundary

`EditorAdapter` supplies three typed operations: an immutable editor snapshot, point/anchor/offset and motion queries, and editor/Vim commands. `CommandKind`, `Command`, `Reply`, `PointQuery`, and `PointReply` make each external operation explicit. Commands correspond to missing source modules' methods rather than replacing normal-mode algorithms. For example, replacement computes its counts, movement ranges, offsets, edit text, and final cursor selection here; the adapter performs the resulting edit. The line undo algorithm computes its own ranges, decides how many buffer undo operations to perform, trims the edits, redoes the traversed transactions, and applies the final transaction here.

The native adapter must implement transactional editor access, movement against the supplied snapshot, native stable anchors, external Vim helpers, registration binding to `dispatch_action`, and GPUI task detachment/logging for reference navigation. Mode switching receives mutable `VimState` so the missing Vim implementation can update mode and temporary-mode state. Commands return errors when the adapter is absent; `placeholder_editor()` never reports an edit, selection, native transaction, or registration as successful. These errors propagate as V results. Hosts should preserve their editor's transaction cleanup on an external error.

Snapshots carry both buffer and display selections, per-buffer line metadata, last-change anchors, and clipping state. Coordinates remain explicitly buffer points, display points, offsets, or opaque native anchors at each adapter call. Undo selection history preserves full anchor selections, including both endpoints, ID, direction, and selection goal.

## Ownership

The native resource is a real `sync.arc.Arc[NativeResource]`; its final owner calls the supplied release function once. Snapshots use a separate real Arc over owned immutable `SnapshotData`, so retained snapshots and their cloned line values safely outlive editor calls. Owned command payloads, strings, edit arrays, and map values move into their destination. Borrowed receivers and explicit callback references prevent accidental consumption. Return values containing managed arrays are explicitly cloned at observation boundaries; direct projection of optional owned payloads is avoided. Pure scalar point/anchor values are copied explicitly where the current checker requires it.

No raw editor pointer or borrowed aggregate is returned. The callback ABI's opaque handle is a native-service boundary; production code never dereferences it. The behavior fixture uses an owned test resource with an explicit destructor, releases its managed fields, and copies snapshot payloads when replacing immutable snapshots.

## Validation

The shared batch driver builds every production declaration with the latest unmodified V, `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. Focused behavior groups cover registrations, operator routes, surround continuation, auto-indent and visual boundaries, Unicode/return replacement and aborts, joins and counted undo, location/temporary-mode behavior, comment/Helix selection history, line-undo Unicode byte offsets and redo balance, and retained ownership. Tests run with AddressSanitizer and UndefinedBehaviorSanitizer. Separate ownership fixtures require a use-after-move diagnostic for a consumed snapshot and accept the corresponding shared-owner clone control. Every compile uses a fresh temporary directory.
