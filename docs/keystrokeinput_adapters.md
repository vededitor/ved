# Keystroke input translation

`keystrokeinput` translates the complete production section of `crates/keymap_editor/src/ui_components/keystroke_input.rs`, lines 1–668 at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The full source blob is `d055f1a6963a0132c62f185c0e4da818e36283e8`; all 25 production functions and 22 comment tokens are mapped. The original GPL-3.0-or-later license is retained. Inline Rust tests after line 668 are excluded from the translation selection; focused V regressions exercise the production behavior.

## Translated behavior

The input owns its recorded and placeholder keystrokes, separate outer and inner focus handles, two focus subscriptions, optional keystroke interceptor, partial stop-binding capture, 300 ms cancellation timer, and a one-shot action element. Modifier-release suppression, search-mode modifier unions, the three-keystroke limit, dummy-key visibility, platform key mapping and real window modifiers follow the source branches and notification order. Stop-binding matching preserves the source's one-key partial-capture behavior and independently handles missing, empty, changed, shortened, partial, mismatched and complete bindings. A timeout clears capture metadata while retaining the typed prefix. Completing the stop sequence removes only the captured suffix.

All render decisions are local. The owned `RenderNode` tree includes source IDs, layout and focus styles, placeholder visibility, keybinding rendering arguments, recording/search indicators, the repeated two-second pulse using the translated GPUI easing function, tooltips, action/click/modifier listeners, and the consumed action slot. The tree is returned in `Arc[RenderNode]` because returning this recursive owning aggregate directly triggers a false moved-descendant diagnostic in the current compiler. The native renderer interprets these exact primitives and materializes GPUI elements; it does not decide which branches to render. Width operations record the original 64-pixel value for native `rems_from_px` conversion. Keybinding style uses the native platform selection, default color, 0.875 rems and Vim mode disabled.

## Required native and sibling services

`Host` is a required typed interface for native focus creation/state, event subscription/interception, timer scheduling, synchronous entity dispatch, event emission, notifications and tracing; it also supplies the current stop action binding, keystroke matching/platform mapping, theme colors and native HSLA operations. The production module contains no successful mock implementation. Tests supply explicit deterministic adapters.

Native subscription and timer operations consume an `InputHandler` and return an owning `NativeHandle` lease. Releasing that lease must cancel the subscription or pending timer and destroy its handler. `InputHandler` owns only a Weak input entity. Invocation upgrades it into an owned `InputCommand`; the dispatcher must resolve the target and call `apply` under a fresh synchronous mutable entity borrow. No mutable model borrow crosses a timer wait. Failed Weak upgrade does not dispatch. Focus-in installs the interceptor once; focus-out drops it. Replacing a timer constructs its replacement before releasing the old lease, matching Rust assignment ordering.

`NativeRelease` requires both `release` and `drop`. Each native release context must explicitly destroy its captured owners. The marked concrete `NativeHandle.drop` drains the owned release context once; typed handlers and explicit destructors avoid the compiler's incomplete cleanup for ordinary stored raw closure captures. Render listeners, tracked focus handles, timer owners and one-shot actions all have explicit recursive destruction.

## Borrowed keystrokes and current compiler limits

`keystrokes()` returns `StrokeView['a]`, with an explicit apostrophe lifetime tied to its input. The private origin field is initialized through `input_reference` and never dereferenced. Accessors read the same `Arc[StrokeStore]` allocation retained by the view. Obtaining a view does not copy keystrokes or their string bytes. The type prohibits external aggregate initialization with `@[noinit]`.

The current unmodified V compiler does not enforce every owner move or mutable access through an aggregate-held loan. Runtime storage guards keep the original allocation valid if such a move is accepted. Mutating an input with a surviving shared view forks its keystroke store before mutation; the old view continues to see its original bytes. Valid Rust ownership permits mutation only after those immutable views end, so ordinary source-valid mutations take the unique, no-copy path. Whole-vector replacement moves a new store while existing views retain the old store. This adaptation is documented separately from strict compiler-negative controls and does not claim complete Rust-equivalent static checking.

## Validation

The complete focused gate passed on unmodified V `0.5.2 929a437` (`929a437f0278ec29a60348bfc04f629b09c28b30`). The focused command is:

```sh
V_COMPILER=$PWD/build/toolchain/v/v python3 scripts/validate_top400_batch4.py --module keystrokeinput
```

The gate audits pinned source identity, all production function signatures and comments; builds every declaration with `-ownership -no-skip-unused -shared`; runs the behavior tests; and compiles precise negative and imported positive ownership controls without broad reachability flags. Runtime regressions assert original storage identity, exact Arc/native release counts, canceled timer inaccessibility, Weak expiry and destruction of nested render actions. All 17 behavior groups passed AddressSanitizer and UndefinedBehaviorSanitizer with exit status 0 and `ASAN_OPTIONS=detect_leaks=0`. Exact release counts and Weak expiry remain asserted. The two strict negative controls reject moved `KeybindingKeystroke` reuse and a local input escaping through the actual `keystrokes()` view API. The imported positive control verifies cloned keystrokes, shared native identity, exact strong counts, one native release and one capture destructor, and expiry of the native handle and its captured string. Unsupported aggregate owner-move checks are not counted as rejected controls.
