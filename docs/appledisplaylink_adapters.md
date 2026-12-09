# Apple display-link translation (rank 965)

The complete `DisplayLink` and `DisplayLinkFrames` control flow is translated:
creation in common run-loop mode, initial pause state, idempotent invalidation,
destruction, active/wake/presentation tracking, early-draw limiting, and pausing
after an idle frame. The tests include both upstream scheduling scenarios.

`DisplayLink` owns an `arc.Arc[DisplayLinkTarget]` and implements `Drop`.
Callback dispatch clones that Arc before invoking its callback, preserving the
Rust retain-before-callback rule. Inspection methods borrow with `&`; mutations
use `mut` instead of `Cell`. `DisplayLinkDebugState` contains only copyable scalars.
The custom destructor explicitly releases its Arc field after invalidation;
the weak-reference regression confirms that the final callback owner expires
when the link leaves scope.

`NativeDisplayLink`, `CreateDisplayLink`, and `MainThreadMarker` are explicit
placeholders for the UI2 Apple platform's Objective-C binding. The portable
bridge records attachment, pause and invalidation state; it does not claim to
register a real CADisplayLink or deliver operating-system vsync. The UI2 host
must obtain the main-thread token and wire the actual native messages. There
is no Rust UI/GPUI dependency. The iOS convenience constructor uses the same
portable bridge until that native binding is supplied.

The translation map covers all 28 production functions and all 32 source
comments. `source_comments.v` retains the original API/safety comments, including
historical GPUI names; the implementation describes the corresponding V/UI2
ownership and host requirements.
