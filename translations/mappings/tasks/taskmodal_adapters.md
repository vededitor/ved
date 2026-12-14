# Task picker translation

`taskmodal` translates all production code in `crates/tasks_ui/src/modal.rs`, lines 1–733, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The exact full-file source blob is `e70d1706162ff13b6af6170e1a8ca710b919d53c`. The map covers 21 function signatures and 12 exact production comment tokens; the source's GPL-3.0-or-later license is retained. Inline Rust tests are excluded by the top400 selection policy. The V behavior tests exercise the production paths.

## Candidate loading and matching

The delegate owns its task store, optional candidate set, overrides, history boundary, matches, selection, prompt, contexts and shared placeholder text. It holds a Weak workspace. `update_matches` returns an owned `UpdateMatchesTask` with separately resumable inventory, LSP and fuzzy stages. Cached candidates skip inventory; missing inventory supplies an empty candidate list. Inventory owns the cloned context Arc only for that native task. The continuation captures the source's cloned LSP-source handles and latest anchor separately, without retaining an extra full context owner across later awaits.

LSP tasks are sorted within each source group by location presence and resolved label. An original-position tie breaker preserves the stable order of equal keys. History remains first, followed by each ordered LSP group and then allowed current tasks. `prefer_lsp` checks whether the outer LSP group vector is empty; nonempty groups with no tasks still suppress current language tasks. The source TODO is preserved: LSP tasks are always added, and the preference filter applies only to current language tasks. The history boundary is computed from the original used-task count before additions.

The fuzzy boundary receives `smart_case=true`, `penalize_length=true`, a maximum of 1000 results and a fresh default cancellation state. These argument meanings were checked against the pinned sibling `crates/fuzzy/src/strings.rs`. The query's original string allocation is moved into an Arc and shared with the native wait. Completion moves that same allocation into the delegate. Matches undergo a stable linear partition by history membership, equivalent to the source's stable boolean-key sort; a binary partition-point search computes the divider. Empty results select zero, and nonempty results clamp the previous selection.

Native UI completion commands upgrade the picker only for synchronous mutation. Missing workspace/candidate updates yield empty candidate input; a missing final picker update is logged through the required native error boundary. Dropping a continuation cancels its native wait and releases its owned query, candidates and captures. Completion also releases its captures immediately.

## Confirmation and rendering

One-shot commands use Rust's Unicode `White_Space` set for the empty-input check while retaining the original, untrimmed command and label. Resolution uses the active context or a default context. Selected task confirmation clones the full resolved task, applies the reveal target, schedules with the requested history flag if the Weak workspace upgrades, and emits dismissal. Completion text is the resolved command label. Deletion removes the known candidate without requerying inventory, and the hover handler preserves propagation/default prevention, checked history-index decrement and picker refresh.

`MatchRow`, `Footer` and `ModalRender` describe every source render branch. They include IDs, inset/sparse/toggle state, highlighted text and positions, default text color, source icons, the LSP bolt overlay, transparent indicator border, muted/small icon styles, history icon or equal-size placeholder, tag truncation, hover delete controls, tooltips, footer borders/spacing, keybindings and action dispatch. Tooltip construction preserves the deliberate extra newline before tags. Footer visibility uses the raw prompt's emptiness, so whitespace-only input can show a one-shot button while execution declines it. The original `spawn-onehshot` button ID is retained.

Modal creation calls the required uniform-picker primitive with the locally constructed delegate and the translated embedded flag. Owned typed `ModalHandler` values forward dismiss and attach events using Weak modal owners. The native renderer materializes the supplied descriptions and must not replace their branch decisions.

## Shared values and external boundaries

The module reuses the complete `tasktemplate` template, terminal and resolved-task value types. `ResolvedTask.native` and `SourceKind.native` retain immutable native metadata that those sibling adapters cannot represent, including exact OS path data. `Path` holds the original native PathBuf allocation through an Arc lease; `TaskContext` keeps native cwd paths separately from lossy display variables. Native adapters must retain this metadata when resolving, cloning and scheduling tasks.

`TaskContexts.context` uses an explicit apostrophe lifetime and returns a reference to an existing context or caller fallback. No context reference is held across an await. The imported scope-escape fixture exercises this actual API. Sibling services remain required typed `Host` methods: task inventory and resolution, context selection, editor LSP enumeration, fuzzy matching, scheduling, native entity/picker operations, language icon lookup, Unicode lowercasing, tag truncation and keybindings. There are no production success stubs.

## Ownership adaptations

Native leases own typed `NativeRelease` contexts with mandatory concrete `drop` dispatch. Marked, idempotent destructors release their captures once. Update, event and delete callbacks are typed owning records rather than stored raw capturing functions.

The current compiler can incorrectly clean up nested moved payloads and aliases of mutable command-array fields. A one-slot owned carrier transfers each located task, and completion commands drain their arrays into the delegate. Their idempotent destructors explicitly release the remaining backing allocations and native/query owners. No task or callback payload is deep-copied to work around these cleanup problems. Stable candidate sorting retains its expected comparison complexity, and history grouping is linear.

The sibling `tasktemplate` types expose immutable fields. Reveal and rerun changes operate under exclusive mutable wrapper borrows and use narrowly scoped `unsafe` scalar assignments. They neither change ownership nor replace owned strings, arrays, maps or native data. This avoids the current compiler's double destruction when an immutable aggregate is rebuilt from its own fields. Runtime tests verify unchanged string-byte identity for the analogous rerun update.

## Validation

The complete focused gate passed on unmodified V `0.5.2 929a437` (`929a437f0278ec29a60348bfc04f629b09c28b30`). Run:

```sh
V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch4.py --module taskmodal
```

The gate audits exact source/comment coverage, builds all production declarations, runs behavior tests and compiles precise negative plus imported positive ownership controls. Behavior and sanitizer checks include native release counts, query/context Weak expiry, cancellation, expired entity completion, mutable UI commands, unchanged candidate order, complete rendering branches and imported native capture destruction. The final layout passed all 15 behavior groups, two strict negative ownership controls and one imported positive control. The negatives identify moved `candidate.task.value.id` and a local `fallback` escaping through the real context API. AddressSanitizer and UndefinedBehaviorSanitizer passed all 15 groups with exit status 0 and `ASAN_OPTIONS=detect_leaks=0`; exact release/count/Weak assertions remained enabled. Every recorded module-file digest matches the validated layout.
