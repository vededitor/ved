# Terminal element validation

The machine-readable final records are `terminal_element_validation.json`, `terminal_element_ownership_validation.json` and `terminal_element_freeze.json`. The freeze includes every module/example source, every ownership fixture and all three per-module script hashes, together with expected hashes for the exact tested native library, behavior executable, sanitizer executable, positive ownership executable and example.

## Reproduce

From the repository root, point `V_COMPILER` at the pinned ownership compiler and create a writable temporary directory as shown below.

```sh
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
export V_COMPILER=../v/v_ownership
python3 scripts/record_terminal_element_translation.py ../upstream/crates/terminal_view/src/terminal_element.rs
../v/v fmt -verify terminalelement examples/terminalelement
V_COMPILER=../v/v_ownership bash scripts/test_terminal_element.sh
V_COMPILER=../v/v_ownership bash scripts/check_terminal_element_ownership.sh
V_COMPILER=../v/v_ownership bash scripts/sanitize_ranks_82_84_86.sh terminalelement
../v/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
  -o build/terminal_element/libterminalelement.so terminalelement
```

The root integration audit independently reconstructs pinned production scope, comments, macros and lexical sites. Native symbol inspection uses `nm -a --defined-only`; bodyless `TerminalLayoutCell.point` and `.cell` signatures are declaration checks, while both IndexedCell and BorrowedIndexedCell forwarders must exist in machine code.

## Focused behavior

Eight test functions exercise nine separately counted native lifetime scenarios:

| Scenario | Behavior checked |
| --- | --- |
| Geometry | Native row-offset conversion, f32 saturation/NaN behavior, next-up row tolerance, Pixels ordering, exclusive bounds, every block family, subcell geometry, stable region merging, named/palette colors and derived formatting composition. |
| Grid | Style merging, byte lengths versus cell counts, combining characters, wide spacers/background ordering, previous-extras skip, inverse blanks, contrast reuse, block flushes, grouped display-row indices and both real interface implementations. |
| Layout | Fractional scale snapping/bottom padding, partial/offscreen viewports, pre-sync search capture, whitespace cursor width, inclusive highlights, saturated offsets, inline height, occlusion and both request-layout IDs. |
| Mouse | Scroll-adjusted left/down/drag, original move/other-button events, simultaneous drag+move, bubble-only dispatch, focus gates, asymmetric middle/right guards, actual hitbox bounds and embedded scroll focus. |
| IME | Read-only selection and commit guard, clear-before-commit, weak-workspace invalidation/telemetry ordering, unguarded marked-text update, UTF16 X offsets and source None/false defaults. |
| Paint | Background/highlight/text/block ordering, Some(empty) marked-text cursor suppression, marked-text background/glyphs, paint-error logging, owning input/key registrations, one-time cursor/tooltip/block takes and scope restoration. |
| Escaped layout | Hitbox, shaped cursor and block wrapper survive element/Host destruction; child final release still sees every parent context alive. |
| Expired weak callback | A retained scroll callback owns its service while its destroyed view fails to upgrade and emits no native work. |
| External original view | A weak scroll callback remains live after its creating element/strong callbacks disappear while an external original view owner survives, then expires after that owner's final release. |

Each scenario checks every acquisition is released exactly once and no native IDs remain live. The positive ownership executable separately checks legal clone/borrow/consumption, child-before-service release and weak expiry with2 acquisitions and2 releases.

Eight negative fixtures require the intended file, exact source line and ownership reason: moved Native, WeakNative, Cells, Callback, TerminalElement and TerminalInputHandler; moving an actively borrowed owner; and reassigning an actively borrowed owner. An unrelated compile error is rejected by the fixture runner.

These gates establish compilation and deterministic local/native-boundary behavior for the translated production scope. They do not claim that all sibling Zed crates, native graphics, PTY execution or every original inline Rust test have been ported. ASan checks invalid memory access/free with leak detection disabled; exact native resource accounting is an independent assertion.
