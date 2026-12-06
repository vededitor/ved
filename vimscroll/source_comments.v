// SPDX-License-Identifier: GPL-3.0-or-later
module vimscroll

// Rust line 14
/// Scrolls up by one line.

// Rust line 16
/// Scrolls down by one line.

// Rust line 18
/// Scrolls right by one column.

// Rust line 20
/// Scrolls left by one column.

// Rust line 22
/// Scrolls up by half a page.

// Rust line 24
/// Scrolls down by half a page.

// Rust line 26
/// Scrolls up by one page.

// Rust line 28
/// Scrolls down by one page.

// Rust line 30
/// Scrolls right by half a page's width.

// Rust line 32
/// Scrolls left by half a page's width.

// Rust line 150
// TODO: Improve the logic and function calls below to be dependent on

// Rust line 151
// the `amount`. If the amount is vertical, we don't care about

// Rust line 152
// columns, while if it's horizontal, we don't care about rows,

// Rust line 153
// so we don't need to calculate both and deal with logic for

// Rust line 154
// both.

// Rust line 186
// scroll off the end.

// Rust line 197
// Special-casing ctrl-b/page-up, which is special-cased by Vim, it seems

// Rust line 198
// to always put the cursor on the last line of the page, even if the cursor

// Rust line 199
// was before that.

// Rust line 209
// The minimum column position that the cursor position can be

// Rust line 210
// at is either the scroll manager's anchor column, which is the

// Rust line 211
// left-most column in the visible area, or the scroll manager's

// Rust line 212
// old anchor column, in case the cursor position is being

// Rust line 213
// preserved. This is necessary for motions like `ctrl-d` in

// Rust line 214
// case there's not enough content to scroll half page down, in

// Rust line 215
// which case the scroll manager's anchor column will be the

// Rust line 216
// maximum column for the current line, so the minimum column

// Rust line 217
// would end up being the same as the maximum column.

// Rust line 223
// As for the maximum column position, that should be either the

// Rust line 224
// right-most column in the visible area, which we can easily

// Rust line 225
// calculate by adding the visible column count to the minimum

// Rust line 226
// column position, or the right-most column in the current

// Rust line 227
// line, seeing as the cursor might be in a short line, in which

// Rust line 228
// case we don't want to go past its last column.

// Rust line 239
// Ensure that the cursor's column stays within the visible

// Rust line 240
// area, otherwise clip it at either the left or right edge of

// Rust line 241
// the visible area.
