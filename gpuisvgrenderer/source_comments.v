module gpuisvgrenderer

// Original production comments, retained with pinned Rust line numbers.
// Rust line 83
// /// When rendering SVGs, we render them at twice the size to get a higher-quality result.
// Rust line 94
// /// A struct holding everything necessary to render SVGs.
// Rust line 100
// /// A parsed SVG document that can be rasterized at any scale.
// Rust line 101
// ///
// Rust line 102
// /// Produced by [`SvgRenderer::parse_svg`] and rasterized by
// Rust line 103
// /// [`SvgRenderer::render_parsed`]. Parsing resolves fonts and converts text
// Rust line 104
// /// to paths, so callers that need to rasterize the same SVG at multiple
// Rust line 105
// /// scales should retain this value to avoid re-paying the parse cost.
// Rust line 108
// /// The font of an SVG `<text>` element, as the values of its presentation attributes.
// Rust line 111
// /// The `font-family` list.
// Rust line 113
// /// The `font-size`, in pixels.
// Rust line 115
// /// The `font-weight`.
// Rust line 117
// /// The `font-style`.
// Rust line 121
// /// The size in which to rasterize the SVG.
// Rust line 124
// /// A width in device pixels. The SVG retains its aspect ratio.
// Rust line 126
// /// An exact width and height in device pixels.
// Rust line 128
// /// A logical scaling factor to apply to the size provided by the SVG.
// Rust line 139
// /// Creates a new SVG renderer with the provided asset source.
// Rust line 147
// // Build the enriched font DB lazily on first SVG render rather than
// Rust line 148
// // eagerly at construction time. This avoids the expensive deep-clone
// Rust line 149
// // of the system font database for code paths that never render SVGs
// Rust line 150
// // (e.g. tests).
// Rust line 173
// // fontdb doesn't recognize CSS system font keywords like "system-ui"
// Rust line 174
// // or "ui-sans-serif", so fall back to sans-serif before any face.
// Rust line 224
// /// Parses SVG data into a [`ParsedSvg`] that can be rasterized at any scale.
// Rust line 229
// /// Returns the advance of `text` drawn by this renderer as a single line of SVG `<text>`.
// Rust line 252
// /// Rasterizes a previously parsed SVG into an image buffer.
// Rust line 279
// /// Renders the given bytes into an image buffer.
// Rust line 299
// // Convert the pixmap's pixels into an alpha mask.
// Rust line 329
// // Cap the size of the rendered pixmap to avoid texture allocation panics
// Rust line 330
// // Related issue: #56466
// Rust line 353
// // Render the SVG to a pixmap with the specified width and height.
// Rust line 514
// // fontdb defaults generic families to Microsoft fonts ("Arial", "Times New Roman")
// Rust line 515
// // which aren't installed on most Linux systems. fontconfig normally overrides these,
// Rust line 516
// // but when it fails the defaults remain and all generic family queries return None.
// Rust line 522
// // No serif font bundled; use sans-serif as best available fallback.
