module replcell

// Original source documentation and inline comments.
/// A notebook cell
// Not sure if this is correct, previous was TODO: this is wrong
/// Creates a cell's buffer along with a task that keeps its injections resolved.
/// This task is subscribed to `LanguageRegistry`'s changes, so that the cell is re-parsed
/// whenever loaded languages change. This is a simpler version of what
/// `LspStore::maintain_buffer_languages` does for other project buffers, but this way does not
/// require registering each cell as a project buffer.
/// Called when user presses Shift+Enter or Ctrl+Enter while editing.
/// Finishes editing and signals to move to the next cell.
// If editing, show the editor
// Prevent the click from propagating
// Preview mode - show rendered markdown
/// Crate a new empty cell
/// Backed by an existing notebook cell
/// Displays a kernel-level failure (e.g. the kernel failed to launch because
/// Python is not installed) as an error output on this cell, so the user gets
/// feedback instead of a spinner that never resolves.
// get the language from the editor's buffer
// TODO: Move base cell render into trait impl so we don't have to repeat this
// Editor portion
// lang badge in top-right corner
// execution status/time at the TOP
// output at bottom
// TODO: Move base cell render into trait impl so we don't have to repeat this
// TODO: Move base cell render into trait impl so we don't have to repeat this
// TODO: Move base cell render into trait impl so we don't have to repeat this
