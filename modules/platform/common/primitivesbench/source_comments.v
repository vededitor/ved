// Source comments retained from the pinned Rust translation.
module primitivesbench

//! Painting many primitives: draw-order assignment (`BoundsTree`), `Scene::finish`
//! sorting and batching, and, through a window, everything from paint to GPU submission.
//!
//! The `random` cases are the general workload: seeded rectangles of every size,
//! scattered and overlapping, painted as a mix of quads, shadows, underlines, filled paths
//! and text. `SEED` and `ITERATIONS` choose the seeds as for `#[gpui::test]`. The fixed
//! patterns isolate the geometry that decides an ordering structure's best and worst
//! cases, such as many primitives overlapping one another (`overlap`, `nested`) or sharing
//! one axis (`stripes`), so a change in `random` can be traced to the shape that caused it.
/// Built and binned before timing, since binning would otherwise dominate what these
/// cases are for. The window paints `path`, and the scene takes a copy of `painted`.
// Log-uniform sizes: mostly small primitives, with a long tail of large ones that
// overlap many others, as in a real window.
// Shaped every frame, as the text element does; the line layout cache makes
// repeated shaping a lookup.
/// Stands in for one glyph's atlas tile. Spread over a few textures, as glyphs of
/// different sizes and fonts are, so batching by texture is exercised.
// Criterion invokes this closure only for selected cases. In particular,
// --list and a paint-only filter must not build every scene.
