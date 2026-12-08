# Inline editor input

This module translates all thirteen production functions of rank 850; the source
contains no production comments. The input state owns the child editor, native
subscription, preview and confirmation tasks, callbacks, language and history.
Each subscription receives its own retained InputEventHandler. An old retained
subscription invokes its original change callback even after a replacement
input becomes active. Callback clones keep their captures alive when invoking them clears or replaces
the pending input. A missing confirmation task preserves the previous task;
preview callbacks replace their task even when the new result is empty.

History traversal preserves the draft and source boundary behavior. Preview text
uses Rust line splitting, singular/plural truncation, and the greater of eight
lines or half the viewport. Syntax highlighting runs only for text previews with
a language. Resizing requests autoscroll only when the block height changes.
Taking the input transfers its tasks and subscription and restores parent focus
only when the child had focus.

The render closure shares a retained child/preview capture. Output owns complete
gpuistyle.TextStyle records and copies the complete player-color snapshot and retains native syntax/status
identities. Native block insertion must use flex style, placement below the
supplied anchor, and priority zero. Native rendering initializes the remaining
EditorStyle fields to defaults, as the source does. GPUI focus, subscription,
buffer, block and drawing operations are typed Host callbacks.

pending_inline_input returns an owned immutable view, avoiding an unchecked
optional-reference escape in the current compiler. The returned input remains
alive independently of the parent. Ten behavior groups exercise callbacks,
task replacement/cancellation, history, failed insertion, preview rendering and
last-owner cleanup; imported fixtures verify a moved render input and retained
positive ownership.
