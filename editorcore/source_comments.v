// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// Exact source comments for the shared types and helper implementations.

// editor.rs:2
// //! This is the place where everything editor-related is stored (data-wise) and displayed (ui-wise).

// editor.rs:3
// //! The main point of interest in this crate is [`Editor`] type, which is used in every other Zed part as a user input element.

// editor.rs:4
// //! It comes in different flavors: single line, multiline and a fixed height one.

// editor.rs:5
// //!

// editor.rs:6
// //! Editor contains of multiple large submodules:

// editor.rs:7
// //! * [`element`] — the place where all rendering happens

// editor.rs:8
// //! * [`display_map`] - chunks up text in the editor into the logical blocks, establishes coordinates and mapping between each of them.

// editor.rs:9
// //!   Contains all metadata related to text transformations (folds, fake inlay text insertions, soft wraps, tab markup, etc.).

// editor.rs:10
// //!

// editor.rs:11
// //! All other submodules and structs are mostly concerned with holding editor data about the way it displays current buffer region(s).

// editor.rs:12
// //!

// editor.rs:13
// //! If you're looking to improve Vim mode, you should check out Vim crate that wraps Editor and overrides its behavior.

// editor.rs:472
// /// The editor will layout itself using `size_full` and will include the vertical

// editor.rs:473
// /// scroll margin as requested by user settings.

// editor.rs:476
// /// The editor will layout itself using `size_full`, but will not have any

// editor.rs:477
// /// vertical overscroll.

// editor.rs:479
// /// The editor will request a vertical size according to its content and will be

// editor.rs:480
// /// layouted without a vertical scroll margin.

// editor.rs:492
// /// When set to `true`, the editor will scale its UI elements with the buffer font size.

// editor.rs:494
// /// When set to `true`, the editor will render a background for the active line.

// editor.rs:496
// /// Determines the sizing behavior for this editor

// editor.rs:531
// /// Prefer not to wrap at all.

// editor.rs:532
// ///

// editor.rs:533
// /// Note: this is currently internal, as actually limited by [`crate::MAX_LINE_LEN`] until it wraps.

// editor.rs:534
// /// The mode is used inside git diff hunks, where it's seems currently more useful to not wrap as much as possible.

// editor.rs:536
// /// Prefer a single line generally, unless an overly long line is encountered.

// editor.rs:538
// /// Soft wrap lines that exceed the editor width.

// editor.rs:540
// /// Soft wrap line at the preferred line length or the editor width (whichever is smaller).

// editor.rs:570
// // HACK: Status colors don't have a real default.

// editor.rs:571
// // We should look into removing the status colors from the editor

// editor.rs:572
// // style and retrieve them directly from the theme.

// editor.rs:664
// /// The configuration currently present in the users settings.

// editor.rs:666
// /// Whether to override the currently set visibility from the users setting.

// editor.rs:784
// /// Addons allow storing per-editor state in other crates (e.g. Vim)

// editor.rs:829
// /// A set of caret positions, registered when the editor was edited.

// editor.rs:832
// /// Currently "selected" change.

// editor.rs:844
// /// Moves to the next change in the list (based on the direction given) and returns the caret positions for the next change.

// editor.rs:845
// /// If reaches the end of the list in the direction, returns the corresponding change until called for a different direction.

// editor.rs:861
// /// Adds a new change to the list, resetting the change list position.

// editor.rs:894
// /// State when no drag related activity is detected.

// editor.rs:896
// /// State when the mouse is down on a selection that is about to be dragged.

// editor.rs:902
// /// State when the mouse is dragging the selection in the editor.

// editor.rs:920
// /// Represents a button that shows up when hovering over lines in the gutter that don't have

// editor.rs:921
// /// any button on them already (like a bookmark, breakpoint or run indicator).

// editor.rs:925
// /// There's a small debounce between hovering over the line and showing the indicator.

// editor.rs:926
// /// We don't want to show the indicator when moving the mouse from editor to e.g. project panel.

// editor.rs:973
// /// Zed's primary implementation of text input, allowing users to edit a [`MultiBuffer`].

// editor.rs:974
// ///

// editor.rs:975
// /// See the [module level documentation](self) for more information.

// editor.rs:979
// /// The text buffer being edited

// editor.rs:981
// /// Map of how text in the buffer should be displayed.

// editor.rs:982
// /// Handles soft wraps, folds, fake inlay text insertions, etc.

// editor.rs:986
// /// Manages the scroll position for the given editor.

// editor.rs:987
// ///

// editor.rs:988
// /// Whenever you want to modify the scroll position of the editor, you should

// editor.rs:989
// /// usually use the existing available APIs as opposed to directly interacting

// editor.rs:990
// /// with the scroll manager.

// editor.rs:992
// /// When inline assist editors are linked, they all render cursors because

// editor.rs:993
// /// typing enters text into each of them, even the ones that aren't focused.

// editor.rs:1082
// /// Whether the cursor is offset one character to the left when something is

// editor.rs:1083
// /// selected (needed for vim visual mode)

// editor.rs:1086
// /// Whether to collapse search match ranges to just their start position.

// editor.rs:1087
// /// When true, navigating to a match positions the cursor at the match

// editor.rs:1088
// /// without selecting the matched text.

// editor.rs:1106
// /// Used to prevent flickering as the user types while the menu is open

// editor.rs:1153
// /// The right margin (vertical scrollbar + minimap width) the editor was

// editor.rs:1154
// /// last laid out with, updated on every prepaint.

// editor.rs:1155
// /// Used later in the frame by `SplitBufferHeadersElement` to shrink the

// editor.rs:1156
// /// width available to buffer headers.

// editor.rs:1158
// /// Whether the horizontal scrollbar was laid out as visible during the last

// editor.rs:1159
// /// prepaint.

// editor.rs:1160
// /// Used by `SplitBufferHeadersElement` to clip buffer headers so they don't

// editor.rs:1161
// /// paint over the scrollbar.

// editor.rs:1172
// /// Active diff review overlays. Multiple overlays can be open simultaneously

// editor.rs:1173
// /// when hunks have comments stored.

// editor.rs:1175
// /// Stored review comments grouped by hunk.

// editor.rs:1176
// /// Uses a Vec instead of HashMap because DiffHunkKey contains an Anchor

// editor.rs:1177
// /// which doesn't implement Hash/Eq in a way suitable for HashMap keys.

// editor.rs:1179
// /// Counter for generating unique comment IDs.

// editor.rs:1321
// /// The full width of the space taken up by the gutter.

// editor.rs:1368
// /// SelectionEffects controls the side-effects of updating the selection.

// editor.rs:1369
// ///

// editor.rs:1370
// /// The default behaviour does "what you mostly want":

// editor.rs:1371
// /// - it pushes to the nav history if the cursor moved by >10 lines

// editor.rs:1372
// /// - it re-triggers completion requests

// editor.rs:1373
// /// - it scrolls to fit

// editor.rs:1374
// ///

// editor.rs:1375
// /// You might want to modify these behaviours. For example when doing a "jump"

// editor.rs:1376
// /// like go to definition, we always want to add to nav history; but when scrolling

// editor.rs:1377
// /// in vim mode we never do.

// editor.rs:1378
// ///

// editor.rs:1379
// /// Similarly, you might want to disable scrolling if you don't want the viewport to

// editor.rs:1380
// /// move. Explicit jumps can opt into revealing folded destinations with [`Self::unfold`].

// editor.rs:1402
// /// Reveals the selected ranges and their folded buffers before scrolling.

// editor.rs:1403
// /// Also applies when selections are unchanged; deferred changes reveal the final selections.

// editor.rs:1630
// // selections, scroll behavior, was newest selection reversed

// editor.rs:1640
// // disable temporarily to allow changing selections without losing the stack

// editor.rs:11839
// // Workaround for typescript language server issues so that methods don't expand within

// editor.rs:11840
// // strings and functions with type expressions. The previous point is used because the query

// editor.rs:11841
// // for function identifier doesn't match when the cursor is immediately after. See PR #30312

// editor.rs:11980
// /// Whether local selection changes need to be broadcast to other

// editor.rs:11981
// /// participants. Defaults to `true`; hubs that can be certain there is no

// editor.rs:11982
// /// audience (e.g. an unshared local project) override this so the editor can

// editor.rs:11983
// /// skip the per-keystroke `set_active_selections` work, which is

// editor.rs:11984
// /// `O(selections)` and pure overhead when nobody is observing.

// editor.rs:11996
// // `is_shared()` is true for a host that has shared the project and for a

// editor.rs:11997
// // collab guest, and stays correct even before peer-join notifications

// editor.rs:11998
// // have propagated locally (unlike a live collaborator count). A purely

// editor.rs:11999
// // local project has no audience, so selections need not be broadcast.

// editor.rs:12264
// // Fallback on using TreeSitter info to determine identifier range

// editor.rs:12560
// // Avoid flicker-like gutter resizes when the line number gains another digit by

// editor.rs:12561
// // only resizing the gutter on files with > 10**min_line_number_digits lines.

// editor.rs:12594
// // runnables, breakpoints and bookmarks are shown in the same place

// editor.rs:12595
// // if all three are there only the runnable is shown

// editor.rs:12632
// /// Returns the line delta from `base` to `line` in the multibuffer, ignoring wrapped lines.

// editor.rs:12633
// ///

// editor.rs:12634
// /// This is positive if `base` is before `line`.

// editor.rs:12667
// /// Returns the unsigned relative line number to display for each row in `rows`.

// editor.rs:12668
// ///

// editor.rs:12669
// /// Wrapped rows are excluded from the hashmap if `count_relative_lines` is `false`.

// editor.rs:12687
// // We find the first row that actually passes the filter and calculate its

// editor.rs:12688
// // delta independently. This ensures accuracy when scrolling, as the first

// editor.rs:12689
// // visible row in `rows` might be a wrap part that is filtered out, which

// editor.rs:12690
// // would otherwise offset the counter for subsequent lines if we used

// editor.rs:12691
// // `rows.start` as the base for enumeration.

// editor.rs:12706
// // Even if we don't number this line, it still counts as a unit

// editor.rs:12707
// // of distance for the relative numbers of lines below it.

// editor.rs:12712
// // We want to ensure here that the current line has absolute

// editor.rs:12713
// // numbering, even if we are in a soft-wrapped line. With the

// editor.rs:12714
// // exception that if we are in a deleted line, we should number this

// editor.rs:12715
// // relative with 0, as otherwise it would have no line number at all

// editor.rs:12752
// /// Emitted when the stored review comments change (added, removed, or updated).

// editor.rs:12754
// /// The new total count of review comments.

// editor.rs:12788
// /// Emitted when an underlying buffer changes, including edits made through another editor.

// editor.rs:12790
// /// Emitted when this editor creates, undoes, or redoes an edit transaction.

// editor.rs:12792
// /// The transaction that changed the editor's buffer.

// editor.rs:13218
// /// If select range has more than one line, we

// editor.rs:13219
// /// just point the cursor to range.start.
