// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiagnostics

// Exact production source comments at their pinned source locations.

// Rust source line 40.
/// Opens the project diagnostics view for the currently focused file.

// Rust source line 45.
/// The `BufferDiagnosticsEditor` is meant to be used when dealing specifically

// Rust source line 46.
/// with diagnostics for a single buffer, as only the excerpts of the buffer

// Rust source line 47.
/// where diagnostics are available are displayed.

// Rust source line 52.
/// The current diagnostic entries in the `BufferDiagnosticsEditor`. Used to

// Rust source line 53.
/// allow quick comparison of updated diagnostics, to confirm if anything

// Rust source line 54.
/// has changed.

// Rust source line 56.
/// The blocks used to display the diagnostics' content in the editor, next

// Rust source line 57.
/// to the excerpts where the diagnostic originated.

// Rust source line 59.
/// Multibuffer to contain all excerpts that contain diagnostics, which are

// Rust source line 60.
/// to be rendered in the editor.

// Rust source line 62.
/// The buffer for which the editor is displaying diagnostics and excerpts

// Rust source line 63.
/// for.

// Rust source line 65.
/// The path for which the editor is displaying diagnostics for.

// Rust source line 67.
/// Summary of the number of warnings and errors for the path. Used to

// Rust source line 68.
/// display the number of warnings and errors in the tab's content.

// Rust source line 70.
/// Whether to include warnings in the list of diagnostics shown in the

// Rust source line 71.
/// editor.

// Rust source line 73.
/// Keeps track of whether there's a background task already running to

// Rust source line 74.
/// update the excerpts, in order to avoid firing multiple tasks for this purpose.

// Rust source line 76.
/// The project's subscription, responsible for processing events related to

// Rust source line 77.
/// diagnostics.

// Rust source line 82.
/// Creates new instance of the `BufferDiagnosticsEditor` which can then be

// Rust source line 83.
/// displayed by adding it to a pane.

// Rust source line 92.
// Subscribe to project events related to diagnostics so the

// Rust source line 93.
// `BufferDiagnosticsEditor` can update its state accordingly.

// Rust source line 108.
// When diagnostics have been updated, the

// Rust source line 109.
// `BufferDiagnosticsEditor` should update its state only if

// Rust source line 110.
// one of the paths matches its `project_path`, otherwise

// Rust source line 111.
// the event should be ignored.

// Rust source line 165.
// Subscribe to events triggered by the editor in order to correctly

// Rust source line 166.
// update the buffer's excerpts.

// Rust source line 174.
// If the user tries to focus on the editor but there's actually

// Rust source line 175.
// no excerpts for the buffer, focus back on the

// Rust source line 176.
// `BufferDiagnosticsEditor` instance.

// Rust source line 218.
// Determine the currently opened path by finding the active editor and

// Rust source line 219.
// finding the project path for the buffer.

// Rust source line 220.
// If there's no active editor with a project path, avoiding deploying

// Rust source line 221.
// the buffer diagnostics view.

// Rust source line 225.
// Check if there's already a `BufferDiagnosticsEditor` tab for this

// Rust source line 226.
// same path, and if so, focus on that one instead of creating a new

// Rust source line 227.
// one.

// Rust source line 274.
/// Enqueue an update to the excerpts and diagnostic blocks being shown in

// Rust source line 275.
/// the editor.

// Rust source line 277.
// If there's already a task updating the excerpts, early return and let

// Rust source line 278.
// the other task finish.

// Rust source line 307.
/// Updates the excerpts in the `BufferDiagnosticsEditor` for a single

// Rust source line 308.
/// buffer.

// Rust source line 324.
// Fetch the diagnostics for the whole of the buffer

// Rust source line 325.
// (`Point::zero()..buffer_snapshot.max_point()`) so we can confirm

// Rust source line 326.
// if the diagnostics changed, if it didn't, early return as there's

// Rust source line 327.
// nothing to update.

// Rust source line 348.
// Mapping between the Group ID and a vector of DiagnosticEntry.

// Rust source line 362.
// If the minimum severity of the group is higher than the

// Rust source line 363.
// maximum severity, or it doesn't even have severity, skip this

// Rust source line 364.
// group.

// Rust source line 388.
// For each of the diagnostic blocks to be displayed in the

// Rust source line 389.
// editor, figure out its index in the list of blocks.

// Rust source line 390.
//

// Rust source line 391.
// The following rules are used to determine the order:

// Rust source line 392.
// 1. Blocks with a lower start position should come first.

// Rust source line 393.
// 2. If two blocks have the same start position, the one with

// Rust source line 394.
// the higher end position should come first.

// Rust source line 414.
// Build the excerpt ranges for this specific buffer's diagnostics,

// Rust source line 415.
// so those excerpts can later be used to update the excerpts shown

// Rust source line 416.
// in the editor.

// Rust source line 417.
// This is done by iterating over the list of diagnostic blocks and

// Rust source line 418.
// determine what range does the diagnostic block span.

// Rust source line 470.
// Finally, update the editor's content with the new excerpt ranges

// Rust source line 471.
// for this editor, as well as the diagnostic blocks.

// Rust source line 473.
// Remove the list of `CustomBlockId` from the editor's display

// Rust source line 474.
// map, ensuring that if any diagnostics have been solved, the

// Rust source line 475.
// associated block stops being shown.

// Rust source line 524.
// If the `BufferDiagnosticsEditor` is currently

// Rust source line 525.
// focused, move focus to its editor.

// Rust source line 536.
// Cloning the blocks before moving ownership so these can later

// Rust source line 537.
// be used to set the block contents for testing purposes.

// Rust source line 541.
// Build new diagnostic blocks to be added to the editor's

// Rust source line 542.
// display map for the new diagnostics. Update the `blocks`

// Rust source line 543.
// property before finishing, to ensure the blocks are removed

// Rust source line 544.
// on the next execution.

// Rust source line 568.
// In order to be able to verify which diagnostic blocks are

// Rust source line 569.
// rendered in the editor, the `set_block_content_for_tests`

// Rust source line 570.
// function must be used, so that the

// Rust source line 571.
// `editor::test::editor_content_with_blocks` function can then

// Rust source line 572.
// be called to fetch these blocks.

// Rust source line 629.
// If the `BufferDiagnosticsEditor` is focused and the multibuffer is

// Rust source line 630.
// not empty, focus on the editor instead, which will allow the user to

// Rust source line 631.
// start interacting and editing the buffer's contents.

// Rust source line 825.
// Builds the content to be displayed in the tab.
