// Modified V translation; source crate has no declared package license.
module tabulartable

// Exact comment inventory from the pinned Rust production source.
//! The reusable tabular-data viewer component.
//!
//! `TableView` owns the [`TableDataEngine`] (client-side filter/sort + display-to-data mapping)
//! and all of the grid rendering over `ui::Table`.
//!
//! It is deliberately source-agnostic: it renders whatever [`TableLikeContent`] it is handed
//! via [`TableView::set_contents`], whether that content comes from the CSV parser or from some
//! other producer (e.g. a database result set).
/// The keyboard cursor: which cell is currently focused for navigation.
/// Both fields are stored in data-space so the selection survives sort/filter changes.
/// In single-cell navigation, `anchor == focus`.
/// Returns display-space bounding box `(min_display_row..=max_display_row, min_col..=max_col)` if both anchor and focus are visible.
/// Map of timing metrics with their duration and measurement time.
/// List of display indices that were rendered in the current frame.
/// Displays all metrics sorted A-Z in format: `{name}: {took}ms {ago}s ago`
/// Background task computing the display-to-data mapping after a filter/sort change.
/// Stored here so that a new change cancels the previous in-flight computation.
/// Performance metrics for debugging and monitoring grid operations.
/// Cached row height, refreshed from the actual text line height on every render.
/// Used to size not-yet-rendered rows for the scrollbar without a full `.measure_all()`
/// pass, so it tracks the real row height instead of a hardcoded guess.
/// Whether the producer feeding this view is currently computing content. While set, the grid
/// shows a loading indicator instead of the (stale or empty) table.
/// The keyboard navigation cursor. `None` until the user first navigates.
/// Replace the data shown by the grid. Recomputes filter menus and column widths, kicks off the
/// display-to-data recomputation, and clears the loading state.
// The old mapping may reference rows removed by this change. Clear it immediately
// rather than leaving the list showing stale rows until the background task below
// recomputes the mapping.
/// Toggle the loading indicator (shown while a producer computes new content).
// plus 1 for the row identifier column
/// Spawns a background task to recompute the display-to-data mapping after a filter or sort
/// change. Storing the task cancels any previous in-flight computation automatically.
// Uses the row height measured on the last render. Cheaper than a full
// `.measure_all()` pass; exact row heights are re-measured on scrolling.
// First single-cell move initializes focus at (0, 0) without skipping
// When moving down, reveal row + 1 (if not already at the end) so that the focused
// cell isn't obscured by the bottom border or horizontal scrollbar overlay.
// When moving up, reveal row - 1 (if not at top) for top peek cushion.
// 1 row of context overlap: moving by (visible_rows - 2) ensures that
// jumping from an edge leaves exactly 1 row of context, perfectly matching the 1-row reveal cushion.
