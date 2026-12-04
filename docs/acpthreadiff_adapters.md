# ACP thread diff translation

This module translates rank 300, `crates/acp_thread/src/diff.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, Git blob `12f83036959bf6efcb3efedab98c470038999285`. Production lines 1–835 contain 30 functions and eight comment tokens. The pinned `acp_thread/Cargo.toml` specifies GPL-3.0-or-later; translated files preserve that license. The source map records actual function signature lines and the exact comment ledger is in `source_comments.v`.

## Implemented behavior

Patch association and validation are local: supported format detection, parser error fallback, operation paths and labels, exact and relative path association, anonymous patch restrictions, duplicate/ambiguous path detection, repeated file detection, non-text rejection, reported-path replacement, and hunk count validation. All reported changes retain a result slot, even if the patch contains no corresponding hunk. Hunk headers, read-only snippet buffers, full-snippet excerpts, language loading, diff construction, and expansion follow the source. Snippet diffs never receive restore/apply operations.

`Diff` implements pending and finalized states, unchanged base capture, native buffer observation, explicit revealed ranges, deferred resolution, changed-text caching, markdown export, file paths, update detection, partial-edit restoration, and finalization. Excerpt sorting uses ascending start and descending end, followed by linear merging of touching or overlapping ranges. Sort complexity remains O(n log n); merging is O(n). Normalization follows the same pinned `crates/text/src/text.rs` rule, replacing CRLF and lone CR with LF. Shared base text is read directly when already normalized. A new file with absent base text remains a change even when its new text is empty.

Pending finalization deliberately preserves the original `new_buffer` field in the finalized state while asynchronously replacing the multibuffer's excerpts with a newly created snapshot buffer. This subtle source behavior is covered by a regression. Deferred `has_changes` does not create native buffers or spawn work. Before asynchronous population finishes, finalized export/change checks use normalized new text; afterward they use the native multibuffer contents.

## Owned asynchronous work

The source async closures are concrete owning `AsyncJob` implementations:

- `HunkJob` awaits language loading, assigns the language, creates a snippet diff, awaits base-text calculation, installs the diff, and expands hunks.
- `PendingUpdateJob` captures immutable text/base snapshots, awaits diff calculation, installs the result, then delivers a weak receiver completion that updates visible ranges only if the model is still pending.
- `FinalizeJob` awaits parsing, drives `BufferDiffBuild`, and delivers a weak completion that clears and repopulates the current multibuffer with the captured ranges and snapshot buffer.
- `BuildFinalizedJob` awaits language loading and parsing, drives `BufferDiffBuild`, installs native hunk ranges, and marks the shared population flag.

`poll()` advances through immediately ready native operations and returns `false` at a pending native wait. The host reschedules it after progress becomes possible. Each job owns its captured entities, strings, registry, waits, and intermediate builder. Dropping a model task cancels and drops the corresponding job; replacing a pending update evaluates the new spawn before releasing the old task, matching assignment order. No borrowed model, window, or `Host` reference is retained across a wait. Completion handler logic lives in `PendingCompletion.apply` and `FinalizeCompletion.apply`.

The two nested futures used by pending finalization are represented by one sequential job with the same dependency and cancellation order. The private generic `with_resolved` helper is specialized to its two actual source callers: ensure the resolved state and then clone the requested native entity. No public arbitrary callback API is removed.

## Ownership representation

GPUI entities, registry references, and shared strings use `sync.arc.Arc`; native registrations and pending completion receivers retain `Weak` references where the source does. The shared `Rc<Cell<bool>>` population flag becomes an Arc atomic boolean, retaining identity between the result and its task. Base text is shared rather than deeply copied during reads. Immutable native buffer/text/rope snapshots are native leases; they are not flattened into strings for diff updates. `snapshot_text` is used only where the source explicitly creates the initial owned base text. Native normalized-buffer construction receives the snapshot lease, replica ID, line ending, and read/write capability.

Private one-slot arrays represent the Rust state alternatives and optional owning values. They allow moving a payload out exactly once without copying a variant from a borrowed aggregate. Deferred new text is moved into resolution once. Native interface contexts also use one-slot ownership so cleanup can move and destroy the concrete value safely. `Drop` implementations release captures, subscriptions, pending waits, and owned allocation storage. Standard `@[markused]` annotations retain concrete destructors reached indirectly through generic Arc/interface dispatch in importing executables; no compiler modification is involved.

`Diff.base_text` returns an explicit apostrophe lifetime borrowing its owner. The private `Paths['a]` views borrow stable input strings only during association and validation. V's maps require owned canonical path-key strings; native path references remain borrowed for comparisons, and keys preserve the same equality classes without copying any native reader, entity, callback, or snapshot state. Parsed path options use explicit presence flags, preserving the difference between missing and empty paths.

## Required native and sibling adapters

`PatchParser` is the missing sibling `diff/patch.rs` parser. It returns owned parsed files and hunks; it does not implement any of this file's matching or validation decisions. `PathServices` provides the platform's `std::path` equality and component suffix operations, canonical equality keys, and the platform-independent `PathStyle::Windows.has_root` operation. Its `key` values must be equal exactly when native paths compare equal. Labels receive the ACP paths' display strings.

`Host` is the required GPUI, Buffer, TextBuffer, BufferDiff, MultiBuffer, language registry, and Markdown interface. All methods are typed and have no successful default stubs. Its native snapshot methods must retain immutable native state without flattening a rope. Its all-buffer hunk query corresponds to the source's min/max anchor range. Optional language/registry vectors contain at most one owner; a ready diff-update result contains exactly one update owner.

Language-load failures use `Host.report_language_load_error(message string)`. This distinct adapter name avoids an upstream V ownership code-generation collision observed when `acpthreadiff` and `vimrepeat` were linked together: the unrelated Vim host's `log_error(u64, &string)` function field caused calls to the original ACP `Host.log_error(string)` interface method to receive a host pointer in place of the message. Renaming this native boundary preserves error logging and fallback behavior. The reduced two-module executable compiles and runs with every declaration included and the compiler unchanged; the aggregate batch smoke test retains coverage of this integration.

The host consumes `AsyncJob` in `spawn`, keeps it alive while its returned task lease lives, polls it through the native executor, and destroys it on completion or cancellation. Native wait leases similarly cancel and release their underlying futures when dropped. `deliver_pending_update` and `deliver_finalization` upgrade the weak receiver, obtain a fresh mutable model borrow, and invoke the translated completion; a released receiver returns an error. Buffer observation installs the concrete `BufferObserver` and releases it when the subscription lease is dropped. `NativeRelease` implementations declare `Drop` and explicitly destroy all captured owners after releasing the corresponding native resource.

These boundaries allow independent compilation and behavioral verification. A running Zed UI still needs the native services. The stateful test host models pending waits, callback delivery, snapshots, multibuffer content, errors, and cancellation; it is not a production backend.

## Validation

The focused gate is:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch3.py --module acpthreadiff
```

It uses unmodified V `5f62b5079ebf2dea05773c4f9a606dced7345d60` (`V 0.5.2 5f62b50`) with `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`. Production adds `-no-skip-unused -shared`. It audits all 30 source functions and eight exact comments, builds every declaration, runs 18 behavior groups, rejects two precise ownership negatives, and runs the positive ownership control.

The negatives check reuse of a moved `Diff` and escape of its borrowed base text. The positive control verifies base-text clone counts, continued validity after moving/dropping the model, final native registry release, and Weak expiry. Behavior tests assert task cancellation, released receiver errors, exact native captured-context release, and registry strong counts before and after async completion. AddressSanitizer and UndefinedBehaviorSanitizer run with runtime leak detection disabled; the exact native release/count/Weak assertions remain enabled. `Point` is a public scalar type for the aggregate module link smoke test.

The focused gate and sanitizer run pass for the final files, including the native rope-snapshot representation. The native host adapter remains required for live UI execution.
