// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// Exact source comments for editor.rs lines 1820–5247.

// editor.rs:1857
// /// Creates a new auto-height editor with a minimum number of lines but no maximum.

// editor.rs:1858
// /// The editor grows as tall as needed to fit its content.

// editor.rs:2105
// // The per-change selection broadcast is skipped while the

// editor.rs:2106
// // project is unshared, so re-publish current selections

// editor.rs:2107
// // once it becomes (re)shared.

// editor.rs:2149
// // todo(lw): Non singletons

// editor.rs:2724
// // skip adding the initial selection to selection history

// editor.rs:2853
// // Disable vim contexts when a sub-editor (e.g. rename/inline assistant) is focused.

// editor.rs:3112
// /// Detaches a task and shows an error notification in the workspace if available,

// editor.rs:3113
// /// otherwise just logs the error.

// editor.rs:3130
// /// Returns the workspace serialization ID if this editor should be serialized.

// editor.rs:3242
// /// Shrinks the sticky gutter width down to fit the current content and keeps latching from

// editor.rs:3243
// /// there, so a settled search snaps to its real width instead of staying stuck at the widest

// editor.rs:3244
// /// line number seen mid-typing.

// editor.rs:3351
// // Disrupt blink for immediate user feedback that the cursor shape has changed

// editor.rs:3369
// /// Returns the anchor to use as the rename target for a selection.

// editor.rs:3370
// ///

// editor.rs:3371
// /// In selection-based modes, like vim's visual mode and helix, the rendered

// editor.rs:3372
// /// block cursor sits one position to the left of the selection's head,

// editor.rs:3373
// /// since the head is the exclusive end of a forward selection. Using the

// editor.rs:3374
// /// head

// editor.rs:3375
// /// directly would place the rename one character past the symbol, for

// editor.rs:3376
// /// example, trailing whitespace, so for a non-empty forward selection we

// editor.rs:3377
// /// shift one point left to land back on the symbol under the cursor.

// editor.rs:3469
// /// Inserted text is normalized to LF line endings before being applied.

// editor.rs:3470
// /// Normalize before measuring inserted text for post-edit offsets.

// editor.rs:3676
// // If the project transaction's edits are all contained within this editor, then

// editor.rs:3677
// // avoid opening a new editor to display them.

// editor.rs:3775
// // this might look odd to put on the background thread, but

// editor.rs:3776
// // `surrounding_word` can be quite expensive as it calls into

// editor.rs:3777
// // tree-sitter language scopes

// editor.rs:3893
// // When the current selection was set by search navigation, suppress selection

// editor.rs:3894
// // occurrence highlights to avoid confusing non-matching occurrences with actual

// editor.rs:3895
// // search results (e.g. `^something` matches 3 line-start occurrences, but a

// editor.rs:3896
// // literal highlight would also mark a mid-line "something" that never matched

// editor.rs:3897
// // the regex). A manual selection made by the user clears this flag, restoring

// editor.rs:3898
// // the normal occurrence-highlight behavior.

// editor.rs:3908
// // If the selection spans multiple rows OR it is empty

// editor.rs:4164
// // Ensure that the edit prediction preview is updated, even when not

// editor.rs:4165
// // enabled, if there's an active edit prediction preview.

// editor.rs:4291
// // Skip folded indicators, unless it's the starting line of a fold.

// editor.rs:4390
// /// Get all display points of breakpoints that will be rendered within editor

// editor.rs:4391
// ///

// editor.rs:4392
// /// This function is used to handle overlaps between breakpoints and Code action/runner symbol.

// editor.rs:4393
// /// It's also used to set the color of line numbers with breakpoints to the breakpoint color.

// editor.rs:4394
// /// TODO debugger: Use this function to color toggle symbols that house nested breakpoints

// editor.rs:4890
// // Fill in the environmental variables from the tree-sitter captures

// editor.rs:5091
// // Reverse order so that the first range is the newest created selection.

// editor.rs:5092
// // Completions will use it and autoscroll will prioritize it.

// editor.rs:5102
// // If we're already at the last tabstop and it's at the end of the snippet,

// editor.rs:5103
// // we're done, we don't need to keep the state around.

// editor.rs:5122
// // Check whether the just-entered snippet ends with an auto-closable bracket.

// editor.rs:5226
// // Reverse order so that the first range is the newest created selection.

// editor.rs:5227
// // Completions will use it and autoscroll will prioritize it.

// editor.rs:5237
// // If snippet state is not at the last tabstop, push it back on the stack
