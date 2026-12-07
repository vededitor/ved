// SPDX-License-Identifier: GPL-3.0-or-later
module redistributablecolumns

// Original production commentary retained verbatim from the pinned Rust source.
// Rust source line 19
/// Drag payload for column resize handles.

// Rust source line 20
/// Includes the `EntityId` of the owning column state so that

// Rust source line 21
/// `on_drag_move` handlers on unrelated tables ignore the event.

// Rust source line 294
/// Computes the preview column fractions produced by dragging the divider after `col_idx`

// Rust source line 295
/// to `drag_fraction` (the cursor's x position expressed as a fraction of the container

// Rust source line 296
/// width). `divider_width` is the resize-divider width as a fraction of the container.

// Rust source line 297
///

// Rust source line 298
/// The on-screen layout only contains the visible columns, with the hidden columns' width

// Rust source line 299
/// budget redistributed across them (see [`redistribute_hidden_widths`]), so the geometry

// Rust source line 300
/// here is done in that visible/redistributed space: the raw `widths` are compacted to the

// Rust source line 301
/// visible columns and scaled to match the rendered layout, the drag is applied there (which

// Rust source line 302
/// also makes neighbor propagation skip hidden columns), and the result is mapped back to

// Rust source line 303
/// the raw widths, leaving hidden columns untouched.

// Rust source line 304
///

// Rust source line 305
/// Extracted as a pure function so the drag math can be unit tested, mirroring the

// Rust source line 306
/// `drag_column_handle` / `propagate_resize_diff` helpers.

// Rust source line 319
// Dividers are only rendered after visible columns, so a hidden `col_idx` should be

// Rust source line 320
// impossible; bail out rather than resizing the wrong column.

// Rust source line 327
// The drag only moves width between visible columns, so `visible_sum` (and therefore

// Rust source line 328
// this scale) is the same before and after the drag, making the mapping back exact.

// Rust source line 450
/// Returns `true` when the column at `idx` is hidden by `hidden`.

// Rust source line 457
/// Redistributes the fractional width budget of hidden columns across the visible columns so the

// Rust source line 458
/// visible columns fill the container instead of leaving a gap. Hidden columns keep their stored

// Rust source line 459
/// width (they are never rendered, so the value is not shown) and `Absolute` widths are left

// Rust source line 460
/// untouched. Returns the widths unchanged when no column is hidden.

// Rust source line 501
/// Fraction-valued counterpart of [`redistribute_hidden_widths`].

// Rust source line 587
// Only the visible columns participate in the layout; filtered columns are skipped entirely

// Rust source line 588
// (no spacer, no divider) so we don't draw a stray resize line where a hidden column was.

// Rust source line 597
// A divider is rendered after every visible column except the last, mirroring the

// Rust source line 598
// original `intersperse` behavior but in terms of visible columns.

// Rust source line 642
/// Builds a single column resize divider with an interactive drag handle.

// Rust source line 643
///

// Rust source line 644
/// The caller provides:

// Rust source line 645
/// - `divider`: a pre-positioned divider element (with absolute or relative positioning)

// Rust source line 646
/// - `col_idx`: which column this divider is for

// Rust source line 647
/// - `is_resizable`: whether the column supports resizing

// Rust source line 648
/// - `entity_id`: the `EntityId` of the owning column state (for the drag payload)

// Rust source line 649
/// - `on_reset`: called on double-click to reset the column to its initial width

// Rust source line 650
/// - `on_drag_end`: called when the drag ends (e.g. to commit preview widths)
