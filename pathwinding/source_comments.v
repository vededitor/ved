module pathwinding

// Original production comments, retained with pinned Rust line references.

// Rust line 1
// //! Path fills by per-pixel winding.

// Rust line 2
// //!

// Rust line 3
// //! [`PathBuilder`](crate::PathBuilder) turns contours into closed chains of

// Rust line 4
// //! monotone quadratic curves. To paint the resulting [`Path`](crate::Path), we compute the

// Rust line 5
// //! winding number at each pixel on the GPU, as in Eric Lengyel's Slug: we

// Rust line 6
// //! cast rays leftward and upward from the pixel and count crossings with the

// Rust line 7
// //! path's curves. Crossings within the pixel contribute partial winding to

// Rust line 8
// //! approximate coverage across its area. Coverage is then determined by the

// Rust line 9
// //! fill rule.

// Rust line 10
// //!

// Rust line 11
// //! To reduce the number of curves tested against each ray, we preprocess the

// Rust line 12
// //! path on the CPU, binning its curves into square cells. Each cell lists the

// Rust line 13
// //! curves intersecting or near it. The cell size is chosen per path to balance

// Rust line 14
// //! the cost of binning against the cost of shading (see `cell_size`).

// Rust line 15
// //!

// Rust line 16
// //! Curves outside a cell's list cannot contribute partial winding, so the

// Rust line 17
// //! binner sums their winding contributions along a leftward ray from the

// Rust line 18
// //! cell's top-left corner into a *backdrop*. For each pixel, the shader starts

// Rust line 19
// //! with this backdrop and adds the contributions of the listed curves. It also

// Rust line 20
// //! corrects the backdrop to account for unlisted curves' contribution between the

// Rust line 21
// //! corner and the pixel.

// Rust line 22
// //!

// Rust line 23
// //! Neighboring cells with the same curve list and backdrop are merged into

// Rust line 24
// //! rectangular [`PathTile`]s, which are uploaded to and drawn by the GPU. For

// Rust line 25
// //! example, a large rectangle can become nine tiles: four corners, four edges,

// Rust line 26
// //! and an interior.

// Rust line 31
// /// A tile lists every curve within this distance of its bounds. Any other curve

// Rust line 32
// /// is more than half a pixel away from the tile, so it cannot contribute partial winding.

// Rust line 33
// /// The extra 1/256 covers the rasterizer snapping tile edges to its subpixel grid.

// Rust line 36
// /// `f32::min`, `max` and `clamp` without IEEE-compliant NaN handling, which costs a

// Rust line 37
// /// compare and blend per call on x86-64's baseline target.

// Rust line 61
// /// A path's curves binned into tiles for one display scale.

// Rust line 66
// /// Every tile's curve list, concatenated.

// Rust line 90
// /// Drops the tiles that lie entirely outside `mask`.

// Rust line 124
// /// Picks the power-of-two cell size that minimizes the estimated time spent

// Rust line 125
// /// binning and shading. Smaller cells list each curve in more cells, which

// Rust line 126
// /// costs CPU time. Larger cells make the shader evaluate each listed curve at

// Rust line 127
// /// more pixels, which costs GPU time.

// Rust line 128
// ///

// Rust line 129
// /// We estimate the binning and shading time by the following cost model,

// Rust line 130
// /// expressed in terms of shader evaluations of one curve at one pixel:

// Rust line 131
// ///

// Rust line 132
// /// ```text

// Rust line 133
// /// cost = listings * (LISTING_CPU_COST + area) + empty_cells * EMPTY_CELL_CPU_COST

// Rust line 134
// /// ```

// Rust line 136
// // The CPU time of a listing and an empty cell, in shader evaluations,

// Rust line 137
// // measured about 634 and 207 on a desktop (RX 6600) and 68 and 21 on an

// Rust line 138
// // integrated GPU (HD 4600). Of the values in between, these lost the least

// Rust line 139
// // on either machine, measuring CPU and GPU time on realistic paths. Walking

// Rust line 140
// // a cell that lists curves has no cost: giving it one made dashed lines use

// Rust line 141
// // larger cells, which cost far more GPU time than it saved on the CPU.

// Rust line 144
// // Smaller cells save GPU time, but on realistic paths they measured

// Rust line 145
// // costing more CPU time than they saved, on both machines.

// Rust line 147
// // Limits the grid's memory and walking time when the estimate undercounts

// Rust line 148
// // empty cells, as when most curves crowd into a few cells of a large path.

// Rust line 164
// // Since curves are monotone, each crosses about `(w + h) / cell_size` grid lines.

// Rust line 190
// /// The path's curves, scaled into device pixels.

// Rust line 193
// /// Per cell, where its list ends in `keys`. Reused while binning, as in a

// Rust line 194
// /// counting sort: `find_spans` stores each cell's count here, and

// Rust line 195
// /// `fill_cells` turns the counts into starts and advances them as it

// Rust line 196
// /// fills each list.

// Rust line 198
// /// Per cell, the winding steps of curves crossing its row's top to its

// Rust line 199
// /// left, other than those it lists.

// Rust line 201
// /// Each cell's listings: a curve's leftmost x above its index.

// Rust line 203
// /// The current row's runs.

// Rust line 205
// /// The previous row's runs, whose tiles the current row can extend down.

// Rust line 213
// /// A curve's run of consecutive cells within a row.

// Rust line 228
// // The extents of a monotone curve can be computed from its endpoints.

// Rust line 247
// // This key sorts curves by leftmost x, which is used by the shader's early exit;

// Rust line 248
// // then by index, so that curves are totally ordered.

// Rust line 266
// // If this curve contributes to cell backdrops, record its contribution

// Rust line 267
// // in the first cell to the right of its span.

// Rust line 320
// // Each listing is copied at most once.

// Rust line 365
// // Both rows' runs are in column order.

// Rust line 384
// // Tiles are trimmed to their curves' extents, so the path is known to be

// Rust line 385
// // filled for pixels outside this box.

// Rust line 389
// // The rasterizer snaps tile edges to its subpixel grid, so it can

// Rust line 390
// // shade a pixel just outside a tile. Where the tile is trimmed, that

// Rust line 391
// // pixel would also be outside the box, and be wrongly filled. Dilate

// Rust line 392
// // the box by more than the largest snapping error to prevent this.

// Rust line 425
// /// Maps finite floats to integers in the same order.

// Rust line 435
// /// Consecutive cells in a row, over columns `start..end`, that would be

// Rust line 436
// /// shaded identically.

// Rust line 442
// /// The cells' list, as a range of `keys`.

// Rust line 450
// /// Whether the two have the same backdrop and list the same curves.

// Rust line 457
// /// Grows a quad to cover a run's quad.

// Rust line 465
// /// The curves in a range of `keys`.

// Rust line 549
// /// Accumulates the bounds and windings of a cell's curves, to trim its quad.

// Rust line 555
// /// Left of and above every curve, no correction applies, so the winding

// Rust line 556
// /// is the backdrop. Right of every curve, it is the backdrop plus the

// Rust line 557
// /// curves crossing the cell's top; below every curve, the backdrop

// Rust line 558
// /// corrected for the endpoints beside the cell's left edge.

// Rust line 592
// /// The top-left and bottom-right corners of the quad to shade, if any:

// Rust line 593
// /// the cell, trimmed to within `MARGIN` of the curves on each side where

// Rust line 594
// /// the winding beyond them leaves pixels unfilled.

// Rust line 650
// /// Whether the curve crosses the horizontal line at `y`. It's half-open,

// Rust line 651
// /// so where two curves meet on the line, exactly one of them crosses it.

// Rust line 656
// /// Each endpoint with the step the shader corrects for it.

// Rust line 661
// /// The curve's x extent between two heights.

// Rust line 675
// // Clamped so rounding can't carry the range past the curve's extent.

// Rust line 695
// /// Solves a*t^2 + b*t + c = 0 for the root in [0, 1] on a monotone piece.
