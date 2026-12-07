module editorautoscroll

// Source commentary retained verbatim at the corresponding translation boundary.
// Rust line 22
/// scrolls the minimal amount to (try) and fit all cursors onscreen
// Rust line 27
/// scrolls the minimal amount to fit the newest cursor
// Rust line 32
/// scrolls so the newest cursor is vertically centered
// Rust line 37
/// Returns the autoscroll strategy configured for navigation to definitions
// Rust line 38
/// and references, based on `go_to_definition_scroll_strategy`.
// Rust line 50
/// scrolls so the newest cursor is near the top
// Rust line 51
/// (offset by vertical_scroll_margin)
// Rust line 56
/// Scrolls so that the newest cursor is the given offset (in display rows)
// Rust line 57
/// from the top of the viewport.
// Rust line 62
/// Scrolls so that the newest cursor is at the top.
// Rust line 67
/// Scrolls so that the newest cursor is at the bottom.
// Rust line 72
/// Applies a given auto-scroll strategy to a given anchor instead of a cursor.
// Rust line 73
/// E.G: Autoscroll::center().for_anchor(...) results in the anchor being at the center of the screen.
// Rust line 167
// Autoscroll only needs the first, last, and newest selections.
// Rust line 305
// Keep the rounding remainder below the target so large margins leave no
// Rust line 306
// slack for the cursor to move without scrolling.
// Rust line 378
// Horizontal autoscroll only needs selections whose head is visible.
// Rust line 432
// If the full selection span (with the same padding used below) doesn't
// Rust line 433
// fit in the viewport, fall back to just tracking the cursor (head)
// Rust line 434
// instead of the whole selection, otherwise autoscroll gives up entirely.
