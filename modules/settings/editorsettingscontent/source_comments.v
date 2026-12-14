// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscontent

// Type and variant documentation retained from editor.rs. Field documentation
// is next to the corresponding declarations in types.v. Rust type-link spelling
// is retained for traceability; the V API is mapped in the translation manifest.

// editor.rs:441
/// Sticky scroll related settings

// editor.rs:501
/// Controls the width of the git diff hunk indicators in the gutter.

// editor.rs:517
/// Width scales automatically with the buffer font size.

// editor.rs:520
/// A fixed pixel width for the git diff indicators.

// editor.rs:559
/// Whether to display code lenses from language servers above code elements.

// editor.rs:576
/// Do not query and display code lenses.

// editor.rs:579
/// Display code lenses from language servers above code elements.

// editor.rs:581
/// Display code lenses in the code action menu.

// editor.rs:616
/// Do not query and render document colors.

// editor.rs:618
/// Render document colors as inlay hints near the color text.

// editor.rs:621
/// Draw a border around the color text.

// editor.rs:623
/// Draw a background behind the color text.

// editor.rs:642
// Don't highlight the current line.

// editor.rs:644
// Highlight the gutter area.

// editor.rs:646
// Highlight the editor area.

// editor.rs:648
// Highlight the full line.

// editor.rs:668
/// Always populate the search query with the word under the cursor.

// editor.rs:670
/// Only populate the search query when there is text selected.

// editor.rs:672
/// Never populate the search query

// editor.rs:676
/// What to do when multibuffer is double clicked in some of its excerpts (parts of singleton buffers).

// editor.rs:693
/// Behave as a regular buffer and select the whole word.

// editor.rs:696
/// Open the excerpt clicked as a new buffer in the new tab, if no `alt` modifier was pressed during double click.

// editor.rs:697
/// Otherwise, behave as a regular buffer and select the whole word.

// editor.rs:720
/// Show the minimap thumb only when the mouse is hovering over the minimap.

// editor.rs:722
/// Always show the minimap thumb.

// editor.rs:746
/// Displays a border on all sides of the thumb.

// editor.rs:748
/// Displays a border on all sides except the left side of the thumb.

// editor.rs:751
/// Displays a border on all sides except the right side of the thumb.

// editor.rs:753
/// Displays a border only on the left side of the thumb.

// editor.rs:755
/// Displays the thumb without any border.

// editor.rs:759
/// Which diagnostic indicators to show in the scrollbar.

// editor.rs:777
/// Show all diagnostic levels: hint, information, warnings, error.

// editor.rs:779
/// Show only the following diagnostic levels: information, warning, error.

// editor.rs:781
/// Show only the following diagnostic levels: warning, error.

// editor.rs:783
/// Show only the following diagnostic level: error.

// editor.rs:785
/// Do not show diagnostics.

// editor.rs:789
/// The key to use for adding multiple cursors

// editor.rs:830
/// The editor will not scroll beyond the last line.

// editor.rs:833
/// The editor will scroll beyond the last line by one page.

// editor.rs:836
/// The editor will scroll beyond the last line by the same number of lines as vertical_scroll_margin.

// editor.rs:840
/// The shape of a selection cursor.

// editor.rs:857
/// A vertical bar

// editor.rs:860
/// A block that surrounds the following character

// editor.rs:862
/// An underline that runs along the following character

// editor.rs:864
/// A box drawn around the following character

// editor.rs:868
/// What to do when go to definition yields no results.

// editor.rs:885
/// Disables the fallback.

// editor.rs:887
/// Looks up references of the same symbol instead.

// editor.rs:892
/// Where to show LSP results that can contain multiple locations.

// editor.rs:909
/// Open the results in a multibuffer.

// editor.rs:912
/// Open the results in a filterable picker.

// editor.rs:916
/// How to scroll the target into view when navigating to a definition or reference.

// editor.rs:935
/// Vertically center the target in the viewport.

// editor.rs:938
/// Scroll the minimum amount needed to make the target visible.

// editor.rs:940
/// Scroll so the target appears near the top of the viewport.

// editor.rs:942
/// Preserve the cursor's vertical position within the viewport, falling

// editor.rs:943
/// back to centering when the cursor is offscreen.

// editor.rs:966
/// Place snippets at the top of the completion list

// editor.rs:968
/// Sort snippets normally using the default comparison logic

// editor.rs:971
/// Place snippets at the bottom of the completion list

// editor.rs:973
/// Do not show snippets in the completion list

// editor.rs:979
/// Default: unified

// editor.rs:998
/// Show diffs in a single unified view.

// editor.rs:1000
/// Show diffs in a split view.

// editor.rs:1005
/// Default options for buffer and project search items.

// editor.rs:1040
/// Whether to allow drag and drop text selection in buffer.

// editor.rs:1074
/// Follow the visibility of the scrollbar.

// editor.rs:1076
/// Always show the minimap.

// editor.rs:1078
/// Never show the minimap.

// editor.rs:1085
/// Default: all_editors

// editor.rs:1102
/// Show on all open editors.

// editor.rs:1104
/// Show the minimap on the active editor only.

// editor.rs:1109
/// Minimum APCA perceptual contrast for text over highlight backgrounds.

// editor.rs:1111
/// Valid range: 0.0 to 106.0

// editor.rs:1112
/// Default: 45.0

// editor.rs:1142
/// Opacity of the inactive panes. 0 means transparent, 1 means opaque.

// editor.rs:1144
/// Valid range: 0.0 to 1.0

// editor.rs:1175
/// Centered layout related setting (left/right).

// editor.rs:1177
/// Valid range: 0.0 to 0.4

// editor.rs:1178
/// Default: 2.0
