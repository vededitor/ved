module webtextsystem

// Source commentary retained verbatim at the corresponding translation boundary.
// Rust line 15
// Cosmic's font IDs index its loaded-font vector. Keep browser IDs in a disjoint namespace.
// Rust line 128
// Another thread may register the same glyph between the read and write locks.
// Rust line 243
// Keep the primary font's baseline and line spacing stable. Browser ink
// Rust line 244
// extents affect raster bounds, not the surrounding editor's line metrics.
// Rust line 251
// Cosmic must not report missing glyphs before Canvas has a chance to replace them.
