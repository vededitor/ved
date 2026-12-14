# Cursor animation ownership translation

This module translates all 37 production functions and 11 production comment
tokens in rank 328, `crates/editor/src/cursor_animation.rs`, from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The standalone test helper and trailing
Rust test module are outside the production scope. The source mapping and exact
comments are recorded in `cursoranimation_translation.json` and `source_comments.v`.

The implementation retains the damped spring equations, corner direction ranking,
short-jump and leading-corner timing, maximum trail distance, checked and capped
frame time, viewport scroll translation, layout-change resets, strict overlap,
and independent snapshots when the newest selection changes. Geometry and
alignment calculations use f32, including native expf/hypotf operations; stable sorting preserves equal-direction order. Bounds intersection retains the GPUI subtraction/addition order.

## Ownership and host adapters

`CursorAnimationState implements Owned` preserves the Rust type's non-Copy
contract. Its explicit `clone()` creates a separate fixed-size snapshot. State
maps and optional remembered snapshots own their values; methods borrow them
through `&` and `mut` receivers. Updating a map entry clones this constant-size
snapshot before replacing it, so no reference to a map entry survives insertion.

`retain` consumes a `SelectionFilter` with mutable `keep(id)` and `drop()` methods. Implementations declare `implements Drop, SelectionFilter` and destroy their captured owners in that destructor. The port consumes the callable with `drop_owned` after the final predicate call. This keeps concrete destruction reachable through the interface on the unmodified compiler. The regression checks mutable predicate state and exact expiry of a captured Arc through Weak.

GPUI points, bounds and pixels have equivalent scalar value types here. The host
supplies monotonic timestamps as u64 nanoseconds in place of `Instant`; use one
clock consistently. No renderer is required to exercise the animation logic,
and no production algorithm is replaced by a placeholder.

## Validation

The latest unmodified V compiler at validation time was V 0.5.2,
`d2f35cf92381fa807eb2fb89546d975ba4397d34`. Every production declaration compiles
with `-ownership -enable-globals -no-parallel -cc gcc -gc none -no-skip-unused`.
Twelve behavioral regression groups pass, including closed-form spring values,
convergence, scroll and layout transitions, invalid input, snapshot independence,
frame-time limits, signed-zero ordering, strict bounds intersection, active-scroll
momentum, short-retarget momentum and retention of existing newest-selection state. A moved
state is rejected by the compiler; the positive clone and borrow control runs.

From the repository root, run:

```sh
V_COMPILER=/absolute/path/to/v python3 scripts/validate_top400_batch2.py --module cursoranimation
```

The script checks the pinned source identity and every mapped production
function and comment before compiling.

The module retains Zed's GPL-3.0-or-later license and the original LengineerC MIT
permission for the adapted cursor physics in `cursoranimation/LICENSE-MIT`.
