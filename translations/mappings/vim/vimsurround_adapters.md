# Vim surround translation adapters

`vimsurround` translates every production function and comment in the pinned `crates/vim/src/surrounds.rs`. Public types include `SurroundPair`, `BracketPair`, and `Vim`. Exact function/comment locations are recorded in `vimsurround_translation.json`.

## Owned inputs and editor access

`add_surrounds`, `delete_surrounds`, and `change_surrounds` consume `Arc[string]`, corresponding to Rust's `Arc<str>`. The first operation also consumes `SurroundsType`. A motion target owns an `Arc[NativeMotion]`, and an explicit sum carrier destroys that target after its final use. Callers retain an input only by cloning its Arc. Tests inspect the corresponding Weak handles and native release counts after each operation.

`Vim` retains a weak editor identity. An operation upgrades it while executing its synchronous editor update; an expired editor follows the source's unavailable-editor branch. `Editor`, `DisplaySnapshot`, `LayoutDetails`, and `NativeMotion` carry concrete destruction hooks. Integration code must invoke these operations on the UI executor that owns the native editor, preserving its exclusive entity-update contract.

Construct snapshots with `new_display_snapshot(id, text, services)`, which consumes the owned text. The backing string is private; `borrowed_text['a]()` exposes a borrow tied to the snapshot's lifetime. Imported ownership controls verify that a caller can inspect the text while its snapshot lives and cannot return that borrow from a local snapshot.

## Typed native boundaries

`VimServices` supplies the missing recording, count, forced-motion, and mode-change functions. `EditorServices` supplies transactions, clipping, snapshots, adjusted or ordinary display selections, edits, and offset/anchor selection updates. `SnapshotServices` supplies native display-coordinate conversions, persistent text-anchor conversions, object and motion ranges, whitespace movement, and surrounding-marker lookup. Their function pointers are stateless; captured state belongs to the associated native resource and its destruction hook. Missing operations fail explicitly.

The `Object` placeholder retains every source enum family and its scalar payload flags. `Motion` owns a native motion value; `MotionKind.current_line` exposes the one variant whose extra handling is implemented in this source. The native adapter handles the full motion payload when producing its range.

`Anchor` represents persistent native value data, including identity/version/offset/bias. A binding must encode the complete Rust anchor value, extending the placeholder's layout if its binding requires more scalar fields. It must never use the token as a pointer to a temporary snapshot. `anchor_before`, `anchor_to_offset`, and `anchor_bias_left` must preserve stable positions across edits; the behavior model tests actual position movement across mutations.

`surround_alias` borrows its input and returns an owned copy on the unchanged branch. This explicitly replaces Rust's returned borrowed `&str` with an independent V string, while preserving every comparison and alias result. Literal aliases remain static strings.

## Ordering and behavior contracts

Addition uses adjusted display selections, applies both insertions in source order, then restores stable anchors. Visual-line surrounds use newlines; visual-block mode restores only the first anchor. Current-line motions receive whitespace trimming before insertion. The editor transaction finishes before the switch back to Normal mode.

Deletion uses ordinary display selections, rejects quote objects on a different line, scans each actual delimiter even when object ranges contain extra spaces, and removes at most one adjoining space on each side when requested. It installs offset selections before applying edits.

Change uses only precomputed bracket anchors. It deduplicates equal resolved pairs, preserves or removes spaces according to the original pair and command side, prevents the closing replacement from crossing the opening replacement, and restores left-biased selection starts after editing. Edit sorting is stable for equal starting offsets.

Preparation returns one optional anchor pair per selection when any pair matches, or an empty array when none matches. `AnyBrackets`, `AnyQuotes`, and mini objects use only the primary selection to select the delimiter type; nearest enclosing range selection preserves the allowed-pair order for ties. All literal, Vim-alias, Helix, unknown-character, Unicode, and empty-input fallback branches are implemented locally.

Behavior regressions use a mutable native-adapter model that applies real text edits and transforms stable anchors. Editor, motion, layout and snapshot handles own actual native allocations; their release hooks validate and free those payloads exactly once. The tests verify resulting text, selection positions, transaction/event order, weak expiry, consumed motion destruction, missing-range cleanup, expired-editor capture cleanup and snapshot/layout release. Separate ownership controls reject a moved owned bracket pair and an escaped snapshot borrow, and accept borrowed input plus destruction of consumed motion and snapshot owners.
