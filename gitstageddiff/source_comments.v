module gitstageddiff

// Original production comments from the pinned Rust source.

// Rust source line 92
/// The workspace item for the staged diff. It wraps a single read-only

// Rust source line 93
/// [`DiffMultibuffer`] over [`DiffBase::Staged`] and delegates the [`Item`]

// Rust source line 94
/// surface to it.

// Rust source line 604
// n.b. the only reason these arrows are here is because we don't

// Rust source line 605
// support "undo" for staging so we need a way to go back.
