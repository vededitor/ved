// SPDX-License-Identifier: GPL-3.0-or-later
module uidatatable

// Source documentation and algorithm notes preserved with Rust source coordinates.
// Rust line 25
/// Represents an unchecked table row, which is a vector of elements.
// Rust line 26
/// Will be converted into `TableRow<T>` internally
// Rust line 29
/// State for independently resizable columns (spreadsheet-style).
// Rust line 30
///
// Rust line 31
/// Each column has its own absolute width; dragging a resize handle changes only
// Rust line 32
/// that column's width, growing or shrinking the overall table width.
// Rust line 73
// h_scroll_offset is negative when scrolled right; subtracting it maps drag_x to the
// Rust line 74
// column's natural (unscrolled) position. Only scrollable columns reach this path —
// Rust line 75
// pinned dividers are rendered non-interactive.
// Rust line 81
/// Resizes `col_idx` such that its right edge sits at `drag_x`, where `drag_x` is in the
// Rust line 82
/// column-strip's natural (unscrolled) coordinate space, relative to its left edge.
// Rust line 149
/// Unlike UniformList, this closure renders only single row, allowing each one to have its own height
// Rust line 225
/// Static column widths (no resize handles).
// Rust line 228
/// Controls widths of the whole table.
// Rust line 231
/// Redistributable columns — dragging redistributes the fixed available space
// Rust line 232
/// among columns without changing the overall table width.
// Rust line 237
/// Independently resizable columns — dragging changes absolute column widths
// Rust line 238
/// and thus the overall table width. Like spreadsheets.
// Rust line 243
/// All columns share space equally (flex-1 / Length::Auto).
// Rust line 245
/// Each column has a specific width.
// Rust line 250
/// Auto-width columns, auto-size table.
// Rust line 258
/// Redistributable columns with no fixed table width.
// Rust line 266
/// Auto-width columns, fixed table width.
// Rust line 274
/// Explicit column widths with no fixed table width.
// Rust line 289
/// Column widths for rendering.
// Rust line 315
/// Table-level width.
// Rust line 338
/// ListHorizontalSizingBehavior for uniform_list.
// Rust line 354
/// A table component
// Rust line 367
/// The number of columns in the table. Used to assert column numbers in `TableRow` collections
// Rust line 371
/// Optional per-column visibility mask. When set, it overrides any filter derived from the
// Rust line 372
/// column width config. Columns whose entry is `true` are hidden.
// Rust line 377
/// Creates a new table with the specified number of columns.
// Rust line 397
/// Sets a per-column visibility mask. Columns whose entry is `true` are filtered out (hidden).
// Rust line 398
///
// Rust line 399
/// This is useful when column visibility is driven by state that isn't part of the column
// Rust line 400
/// width config (for example a `Static`/`Explicit` width config). When set, this overrides
// Rust line 401
/// any filter derived from the column width config.
// Rust line 407
/// Disables based styling of row cell (paddings, text ellipsis, nowrap, etc), keeping width settings
// Rust line 408
///
// Rust line 409
/// Doesn't affect base style of header cell.
// Rust line 410
/// Doesn't remove overflow-hidden
// Rust line 416
/// Enables uniform list rendering.
// Rust line 417
/// The provided function will be passed directly to the `uniform_list` element.
// Rust line 418
/// Therefore, if this method is called, any calls to [`Table::row`] before or after
// Rust line 419
/// this method is called will be ignored.
// Rust line 439
/// Enables rendering of tables with variable row heights, allowing each row to have its own height.
// Rust line 440
///
// Rust line 441
/// This mode is useful for displaying content such as CSV data or multiline cells, where rows may not have uniform heights.
// Rust line 442
/// It is generally slower than [`Table::uniform_list`] due to the need to measure each row individually, but it provides correct layout for non-uniform or multiline content.
// Rust line 443
///
// Rust line 444
/// # Parameters
// Rust line 445
/// - `row_count`: The total number of rows in the table.
// Rust line 446
/// - `list_state`: The [`ListState`] used for managing scroll position and virtualization. This must be initialized and managed by the caller, and should be kept in sync with the number of rows.
// Rust line 447
/// - `render_row_fn`: A closure that renders a single row, given the row index, a mutable reference to [`Window`], and a mutable reference to [`App`]. It should return an array of [`AnyElement`]s, one for each column.
// Rust line 462
/// Enables row striping (alternating row colors)
// Rust line 468
/// Hides the border lines between rows
// Rust line 474
/// Sets a fixed table width with auto column widths.
// Rust line 475
///
// Rust line 476
/// This is a shorthand for `.width_config(ColumnWidthConfig::auto_with_table_width(width))`.
// Rust line 477
/// For resizable columns or explicit column widths, use [`Table::width_config`] directly.
// Rust line 483
/// Sets the column width configuration for the table.
// Rust line 489
/// Enables interaction (primarily scrolling) with the table.
// Rust line 490
///
// Rust line 491
/// Vertical scrolling will be enabled by default if the table is taller than its container.
// Rust line 492
///
// Rust line 493
/// Horizontal scrolling will only be enabled if a table width is set via [`ColumnWidthConfig`],
// Rust line 494
/// otherwise the list will always shrink the table columns to fit their contents.
// Rust line 525
/// Pins the first `n` columns so they remain visible during horizontal scrolling.
// Rust line 526
///
// Rust line 527
/// Pinned columns are rendered in the same list item as scrollable columns, so row heights
// Rust line 528
/// remain consistent across all columns including variable-height rows.
// Rust line 529
/// Only supported when using `ColumnWidthConfig::Resizable`.
// Rust line 543
/// Hides the default hover background on table rows.
// Rust line 544
/// Use this when you want to handle row hover styling manually via `map_row`.
// Rust line 550
/// Provide a callback that is invoked when the table is rendered without any rows
// Rust line 560
/// True when the table should render a pinned section and a separate scrollable section.
// Rust line 561
/// `pinned_cols == 0` and `pinned_cols >= cols` both fall back to a single-section layout.
// Rust line 645
// NOTE: `h_flex()` sneakily applies `items_center()` which is not default behavior for div element.
// Rust line 646
// Applying `.flex().flex_row()` manually to overcome that
// Rust line 659
// Only `Resizable` columns (independent absolute pixel widths) should leave the wrapper
// Rust line 660
// hugging their combined width so the row border stops at the last column. Percentage
// Rust line 661
// widths (`Redistributable`) need a full-size ancestor for their fractions to resolve
// Rust line 662
// against, and `flex_1`/auto cells are meant to stretch across the whole row anyway.
// Rust line 696
// Drop filtered columns before splitting into pinned/scrollable sections. The number of
// Rust line 697
// pinned columns that survive filtering determines where the kept cells are split.
// Rust line 705
// Scrollable section: overflow_x_scroll + track_scroll so GPUI handles the visual
// Rust line 706
// shift natively without requiring per-scroll re-renders of list items.
// Rust line 707
// restrict_scroll_to_axis lets vertical scroll events pass through to the list.
// Rust line 778
// Keep the original column index alongside each visible header so that resize info
// Rust line 779
// (which is indexed by original column position) stays correct after filtering.
// Rust line 875
/// Per-column visibility mask. When `Some`, columns whose entry is `true` are filtered
// Rust line 876
/// out (hidden) and not rendered. Indices map to the table's original column positions.
// Rust line 878
/// Scroll handle shared by all scrollable sections in rows and headers.
// Rust line 879
/// When `pinned_cols > 0`, each row's scrollable section tracks this handle so all rows
// Rust line 880
/// scroll together without requiring per-scroll re-renders.
// Rust line 920
/// Sets the per-column visibility mask. Columns whose entry is `true` are hidden.
// Rust line 927
/// Returns `true` when the column at `col_idx` should be rendered (i.e. not filtered out).
// Rust line 934
/// Builds resize dividers for the given column range, positioned absolutely from `left: 0`.
// Rust line 935
/// When `interactive` is false, dividers render as plain visual lines with no drag/click handlers.
// Rust line 954
// Add a resize divider after every column, including the last.
// Rust line 955
// For the last column the divider is pulled 1px inward so it isn't clipped
// Rust line 956
// by the overflow_hidden content container.
// Rust line 1025
// Non-interactive: pinned columns don't visually shift with scroll, so resizing them would
// Rust line 1026
// need separate drag-math from the scrollable columns. Header double-click reset still works.
// Rust line 1057
// Sized inner div gives the overflow container something to scroll against.
// Rust line 1101
// Shared by every row's scrollable section so they scroll in lockstep, and read by
// Rust line 1102
// on_drag_move to compensate drag_x for the horizontal scroll offset.
// Rust line 1126
// Pinned mode sizes each row internally, so no fixed table_width or h_scroll_container.
// Rust line 1322
// Attach vertical scrollbars (converts Div → Stateful<Div>)
// Rust line 1338
// Works for both modes since they share horizontal_scroll_handle.
// Rust line 1344
// With pinned columns the scrollbar should only span the scrollable area.
// Rust line 1345
// An absolute overlay inset on all sides then overriding left to pinned_width
// Rust line 1346
// gives the correct bounds (full height via top+bottom, correct width via
// Rust line 1347
// right+left) without needing to hardcode the scrollbar thickness.
