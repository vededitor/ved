# Editor split validation

> Historical record: compiler versions, syntax, workarounds and results below
> describe the original validation. Current builds use the latest upstream V
> and apostrophe lifetimes; see the [compiler setup instructions](../README.md#compiler-bootstrap).

Rank 42 was translated and validated with V ownership mode using the canonical
`v_ownership_serial` compiler, reported as `V 0.5.2 947109a`. Its SHA-256 is
`014894e54a73dad42d1d507beff88be2d8a2d2d06fb7ad1041d8b34e3ad817d7`.
The compiler patches and pinned ownership documentation are recorded in
`docs/toolchain.json`. This module did not modify the compiler or suppress
ownership checks.

| Gate | Result |
| --- | --- |
| Source coverage | All 79 production function entries have executable V mappings |
| Comment coverage | All 40 source-prefix comments preserved exactly: 16 production and 24 inside excluded diagnostic helpers |
| Native behavior and lifecycle suite | 25 tests passed |
| AddressSanitizer | The same 25 tests passed with ownership mode, GCC and `-gc none`; no memory-error or double-free diagnostics |
| Invalid public API examples | All 8 rejected on their intended fixture filename and line, without unrelated errors |
| Valid public API example | Scoped borrowing and explicit owner/query clones accepted |
| Native shared library | The complete `editorsplit` module compiled to `build/libeditorsplit.so`, exit 0 |

Every compilation uses `-ownership -enable-globals -nocache -no-parallel`.
Sanitizer instrumentation adds `-fsanitize=address -fno-omit-frame-pointer -g`
and runs with `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. Leak scanning is
disabled; the tests independently assert exact native resource release and
cancellation counts. An empty log is not treated as evidence of successful
compilation: the recorded compiler/runner process exits are zero.

`editor_split_validation.json` records the pinned Rust source hash, compiler
hash, all twelve module/test V hashes, test names, command flags and artifact
hashes. The V hashes stayed unchanged through the final native, sanitizer,
shared-library and ownership-boundary checks.

## Behavior and resource coverage

Patch tests cover clipping, edit coalescing, the initial zero-length edit,
inclusive final-union points, grouping excerpts from one buffer, lockstep
source/target pairing and short target sequences. Excerpt tests cover whole-line
projection, merged contexts rebuilding both sides, removing a missing buffer,
remote buffer IDs distinct from native entity IDs, UTF-8 byte offsets and
duplicate selection-map replacement.

Editor tests check RHS/LHS creation settings, companion setup, shared scrolling,
unshare ordering, soft-wrap copying, focus/action propagation, width thresholds
and fallback metrics, expired workspace handling, cursor clipping and restoration
of suppressed selection callbacks after an error. Event tests project LHS
excerpt expansion and opening selections, forward folding changes, and route
search events using the selected side rather than later focus changes. Item
and rendering tests distinguish RHS metadata from focused-side navigation,
unified/pending/realized split controls, horizontal toolbar and hint layouts,
vertical tooltip content, small hint text and modifier glyphs, secondary-modifier
settings navigation, width deferral and expired renderer captures. Missing
adapters and wrong reply tags fail.

The hosted-state lifecycle regression places the actual returned V
`SplittableEditor` in the native registration. After the original owner is
released, a cloned outward entity keeps that state alive. Releasing the final
external owner removes the stored state and releases both editor entities,
split state and all eight subscriptions exactly once. Scroll anchors are
converted before those display-map owners release.

Search regressions cover weak-editor expiry, captured query destruction,
original-side tokens after focus changes, explicit task transfer, completion
and abandonment. Native cancellation occurs on release of an unfinished task.
The optional-view test checks absent/present `is_some()` values and explicitly
retains the LHS entity so it can outlive unsplitting; scroll conversion still
precedes its final release.

## Public ownership boundary

The compile-only negative fixtures reject a moved native handle, moved editor
state, an escaped editor view, moving the owner with a live RHS view, moving
the owner with a live LHS view, mutable unsplitting with either view still live,
and reusing a consumed query Arc. The positive fixture scopes editor inspection
and explicitly clones owners and the shared query. The runner requires each
expected diagnostic on the fixture's exact error line and rejects unrelated
module or fixture errors.

Public accessors use `EditorRef[^a]` with a direct owner borrow. Optional-side
accessors carry an explicit presence tag instead of a V Option; callers check
`is_some()`. Task/resource payloads use explicit owned-array transfer. These
forms address concrete compiler gaps discovered during validation. Historical
unsafe API forms were tested only with `-check`, never executed; their exact
limitations and preserved reproductions are documented in
`editor_split_compiler_limitations.md`. The required gate tests the final safe
API and does not waive any rejected-case requirement.

## Scope and reproduction

The original Rust file is pinned at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Its eight `#[cfg(test)]` diagnostic
helpers and trailing inline test module are excluded under `top50.txt`.
These are focused V regressions, not a claim that the Rust suite ran.
Native Editor, GPUI, Workspace, settings, buffer-diff and split-editor-view
services remain the explicit adapters in `editor_split_adapters.md`.
No graphical application or native service end-to-end success is claimed.

```sh
V_COMPILER=/path/to/v_ownership_serial ./scripts/test_editorsplit.sh
V_COMPILER=/path/to/v_ownership_serial ./scripts/test_editorsplit_asan.sh
V_COMPILER=/path/to/v_ownership_serial python3 scripts/check_editorsplit_ownership.py
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" /path/to/v_ownership_serial \
    -ownership -enable-globals -nocache -no-parallel \
    -shared -o build/libeditorsplit.so editorsplit
python3 scripts/audit_editor_split.py /path/to/pinned/split.rs
```
