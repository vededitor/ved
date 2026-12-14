# Go to line translation

This module translates rank 341, `crates/go_to_line/src/go_to_line.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (Git blob `439929d8fb647f19272ac20e19a2203c7b60d098`). Production lines 1–350 contain 14 functions and one comment token. The source crate is licensed GPL-3.0-or-later; the translated files retain that license. The exact comment token is recorded in `source_comments.v` and the source map.

## Implemented behavior

`GoToLine` implements editor observation, weak toggle registration, constructor state, Tab placeholder completion, focus forwarding, query parsing, relative line saturation, buffer/anchor mapping, temporary row highlights, confirmation, cancellation, blur handling, release-time scroll restoration, and the complete modal rendering description. The excerpt maximum and all query decisions are computed here. Both relative and absolute queries preserve the source's permissive invalid-column handling and one-based input convention. Rust Unicode whitespace and checked `u32` parsing are implemented explicitly. Relative `u32` to `i32` conversion is an explicit bit-preserving conversion because this V compiler's `int` is wider than Rust `i32`; unsigned negation preserves Rust release-build overflow behavior.

## Typed native boundaries

`Host` is the required interface to the untranslated GPUI/editor/buffer/theme services. Its methods have no successful default implementations. Native integrations provide exact snapshot, anchor, caret, focus, scroll, highlight, selection, theme, and registration operations. `BufferSnapshot` owns the native snapshot lease while coordinate conversion runs. `RenderedModal` records all source layout, style, key-context, action, child-editor, and help-text settings for the native renderer.

The installed `EditorObserver`, `RegisteredToggle`, `TabAction`, `LineEditorListener`, `ReleaseListener`, `CancelAction`, and `ConfirmAction` are concrete translated callbacks. The host must invoke the registered release listener with the live model and native window/application context before destroying that model, as GPUI's `on_release` does. The model owns its changed/release subscription leases. This callback obligation belongs to the native lifecycle bridge; no borrowed window or application reference is retained by the model.

## Ownership

Editor, buffer, workspace, focus, and subscription handles use `sync.arc.Arc[NativeHandle]`. Registrations that captured weak entities in Rust retain `Weak` handles, so a stored Tab or toggle action cannot keep a released editor alive. Help strings use `Arc[string]`; rendering the unchanged label and completing a placeholder clone the shared owner rather than the text. `GoToLine` explicitly destroys its owned leases and subscriptions, and temporary upgraded Tab leases are explicitly released. Read methods borrow their receivers and source strings.

`NativeRelease` is an owning callable interface with a required `drop()` method. Concrete adapters declare `Drop`, release any captured resources in `drop()`, and are consumed by `native_handle`. `NativeHandle` uses an owned one-slot carrier, invokes the native release operation exactly once, then destroys the callback context. No raw capturing function pointer is retained. Tests check strong counts, weak expiry, and exactly-once native release including captured context destruction.

## Validation

Validated with unmodified V `5f62b5079ebf2dea05773c4f9a606dced7345d60` (`V 0.5.2 5f62b50`) using `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`. The production build additionally uses `-no-skip-unused -shared`. The full source/comment audit, all declaration build, 12 behavior groups, two negative ownership fixtures, and positive ownership control pass. The behavior executable also passes AddressSanitizer and UndefinedBehaviorSanitizer with runtime leak detection disabled; exact native release/count/Weak expiry assertions remain enabled.

The negatives check use after moving a modal request and escape of a native handle borrowed from a local Arc. The positive control checks shared clone counts and final Weak expiry. Run the complete focused gate from the repository root:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch3.py --module gotoline
```

`Point` is a public scalar type suitable for a combined module link smoke test. Native UI execution requires a concrete `Host`; the behavioral tests use a stateful typed host to verify every translated branch without claiming a working GPUI backend.

The final destructor pass also drains and frees owned callback/subscription array allocations under `-gc none`, with idempotence guards. Failed toggle paths release temporary editor upgrades, workspace leases are released after use, and tests assert editor counts plus workspace/snapshot Weak expiry. The full gate and sanitizer run pass after these changes.
