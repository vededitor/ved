module pickershape

// Exact production comments retained from crates/picker/src/shape.rs.
// Rust line 9
// /// Absolute position of left most side of the picker
// Rust line 11
// /// Absolute position of right most side of the picker
// Rust line 13
// /// Absolute position of top most side of the picker
// Rust line 15
// /// Absolute position of bottom most side of the picker
// Rust line 17
// /// Relative position of divide between results and preview,
// Rust line 18
// /// either a height or a width depends on previews layoutmode.
// Rust line 19
// /// Should be zero when preview is disabled or hidden
// Rust line 31
// /// Size type that is the sum of a relative size to the viewport and a
// Rust line 32
// /// size relative to the font size (Rems). You can
// Rust line 33
// /// add/subtract/multiple/divide to your harts content but once you
// Rust line 34
// /// need a single unit you must provide a window to get it.
// Rust line 81
// /// Returns this size as [`Rems`] when it has no viewport-relative
// Rust line 82
// /// component. Used to derive a rems-based minimum from an initial
// Rust line 83
// /// size without needing a [`Window`].
// Rust line 182
// /// Returns the fraction of the viewport that this describes.
// Rust line 183
// /// Guaranteed to be between zero and one
// Rust line 205
// /// The default size for a plain picker (no preview): a fixed standard width
// Rust line 206
// /// and a standard *max* height that the picker shrinks below when it has
// Rust line 207
// /// little content.
// Rust line 220
// /// This may be persisted between zero and three times:
// Rust line 221
// /// - for a user resized picker without preview
// Rust line 222
// /// - for a user resized picker with preview below
// Rust line 223
// /// - for a user resized picker with preview right
// Rust line 232
// /// Minimum size of the preview pane. Along the split axis this only needs to
// Rust line 233
// /// be large enough to grab the divider and shrink it back.
// Rust line 241
// // Modals are placed at 5 rems from the top we also do not want them to go
// Rust line 242
// // over the lower bar so clear another 5 rems there.
// Rust line 257
// /// Minimum total picker width for the given layout, composed from the
// Rust line 258
// /// results and preview minimums (they stack along the split axis and share
// Rust line 259
// /// the cross axis).
// Rust line 271
// /// Minimum total picker height for the given layout. See [`Self::min_width`].
// Rust line 283
// /// Clamps a width in pixels to the configured min/max width.
// Rust line 295
// /// Clamps a height in pixels to the configured min/max height.
// Rust line 307
// /// Clamps the picker's width by moving its left edge back into bounds.
// Rust line 308
// ///
// Rust line 309
// /// For a preview-to-the-right drag the preview is corrected by the same
// Rust line 310
// /// amount any snap moves the edge, so the results pane keeps its size at the
// Rust line 311
// /// boundary.
// Rust line 327
// /// Clamps the picker's width by moving its right edge back into bounds.
// Rust line 328
// /// See [`Self::clamp_left_edge`].
// Rust line 344
// /// Clamps the picker's height by moving its bottom edge back into bounds.
// Rust line 345
// /// See [`Self::clamp_left_edge`].
// Rust line 361
// /// Clamps the divider between the results and the preview so both panes stay
// Rust line 362
// /// above their minimums. Runs last in each side's clamp so the divider gets
// Rust line 363
// /// the final say after the outer edges have been bounded.
// Rust line 398
// /// Clamps a whole picker rect (results + preview) into bounds: the total size
// Rust line 399
// /// against the per-layout min/max, then the divider so both panes keep their
// Rust line 400
// /// minimums. Width is clamped about its center, height anchored at the top.
// Rust line 401
// ///
// Rust line 402
// /// This is idempotent on an already-bounded rect, so it can run on every
// Rust line 403
// /// render and drag-start read without shifting an in-bounds shape.
// Rust line 435
// //        W              V: full width     xxxxx: picker modal
// Rust line 436
// // -----xxxxx------      left = (V - W) / 2
// Rust line 437
// //     L     R           right = left + W = (V/2 - W/2) + W =  V/2 + W/2
// Rust line 451
// /// The picker rect with all bounds applied (total size and divider). This is
// Rust line 452
// /// the single source of truth for sizing during render and for seeding a
// Rust line 453
// /// drag, so a shape left dirty (e.g. after a layout toggle changes the
// Rust line 454
// /// minimums) is sanitized identically everywhere and never jumps on the
// Rust line 455
// /// first drag.
// Rust line 499
// /// How far the center of the picker has been moved during dragging
// Rust line 500
// /// this allows extending it on one side without the picker centering during
// Rust line 501
// /// the resize. The drag is clamped to the size bounds (see
// Rust line 502
// /// [`Side::current_position_and_shape`]), so the center stays in bounds too.
// Rust line 505
// // picker should be centered
// Rust line 509
// // shifting the picker by this uncenters it again
// Rust line 521
// // Work from the total picker size (full) to keep the divider from
// Rust line 522
// // growing the picker when dragged.
// Rust line 553
// /// The clamped total height of the picker for the given layout.
