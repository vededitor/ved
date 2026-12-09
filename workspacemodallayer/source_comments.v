// Original source comments retained verbatim for provenance.
// Rust API names below refer to their mapped V equivalents in layer.v.
module workspacemodallayer

// A modal that hosts a picker forwards its own focus handle to the inner picker,
// so the modal layer recognizes a reopenable picker by focus identity rather than
// requiring each modal wrapper to implement its own opt-in.
// Kept alive (hidden) rather than dropped on dismissal so `ReopenLastPicker`
// can reveal it again with its exact prior state. Left intact across
// non-reopenable modals (e.g. the command palette), which may trigger the reopen.
// Set when a reveal was requested while another modal was still active (e.g. one
// that is dismissed only after the reopen action fires). The reveal then happens
// once that modal closes, so it doesn't matter whether the triggering modal is
// dismissed before or after the action dispatches.
/// Toggles a modal of type `V`. If a modal of the same type is currently active,
/// it will be hidden. If a different modal is active, it will be replaced with the new one.
/// If no modal is active, the new modal will be shown.
///
/// If closing the current modal fails (e.g., due to `on_before_dismiss` returning
/// `DismissDecision::Dismiss(false)` or `DismissDecision::Pending`), the new modal
/// will not be shown.
// Opening a modal explicitly supersedes any reveal that was waiting for the
// layer to become free.
/// Shows a modal and sets up subscriptions for dismiss events and focus tracking.
/// The modal is automatically focused after being shown.
/// Reveals the most recently stashed reopenable modal, if any. Returns whether
/// a modal was revealed.
// Another modal is still closing (e.g. one that dismisses only after this
// action fires). Reveal once it is gone; see `hide_modal`.
/// Attempts to hide the currently active modal.
///
/// The modal's `on_before_dismiss` method is called to determine if dismissal should proceed.
/// If dismissal is allowed, the modal is removed and focus is restored to the previously
/// focused element.
///
/// Returns `true` if the modal was successfully hidden, `false` otherwise.
// A reveal was requested while this modal was still active; now that the layer
// is free, honor it.
/// Returns the currently active modal if it is of type `V`.
