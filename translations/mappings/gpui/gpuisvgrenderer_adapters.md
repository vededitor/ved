# SVG renderer translation

Port of `crates/gpui/src/svg_renderer.rs` at the pinned Zed revision. All 19 production functions and the complete production comment inventory are mapped in `gpuisvgrenderer_translation.json`.

## Local behavior

The V module implements width-preserving and exact sizing, smooth 2x rendering, proportional 8192-pixel bounds, fractional raster transforms, pixel conversion traversal, alpha-mask extraction, XML escaping and recursive underline widths. Font handling preserves lazy system/enriched databases, shared snapshots with copy-on-write updates, the 64 MiB owned-font budget, collection-face index mapping, the 16,384-entry fallback cache, emoji-family selection and the five generic-family fallbacks.

## Ownership

`SvgTextFont['a]` carries explicit string borrows. Parsed trees and pixel buffers are owners; native trees release through `Drop`. Temporary parsed trees are consumed with `drop_owned` on success and error, including rendering and text measurement. This prevents upstream escape promotion from retaining a temporary native tree after a returned image is independent of it. Rendered images, font bytes, database snapshots and resolver state use explicit `sync.arc` clones where Rust shares `Arc` ownership. Font-file replacement creates an independent collection so prior snapshots remain valid. Resolver closures own their retained renderer and database; callbacks receive borrowed arguments.

## Missing sibling and native services

`Host` is the typed boundary for `AssetSource`, usvg parsing/default font resolution, resvg rasterization, fontdb loading/querying, ttf_parser glyph lookup, the Unicode Emoji_Presentation property, filesystem access and GPUI's premultiplied RGBA-to-BGRA conversion. Defaults return a descriptive error, or panic where the source callback has no error channel. They do not fabricate fonts, SVG trees or pixels. A process integration must share one `SystemFonts` handle among its renderers, corresponding to Rust's static lazy database; enriched databases remain renderer-specific.

Native integration is pending. Deterministic test hosts exercise the translated algorithms, and an independent C counter verifies parsed native trees are released after rasterization. The gate also executes behavior and ownership-positive fixtures under AddressSanitizer/UndefinedBehaviorSanitizer and checks a moved-tree rejection. Leak detection is disabled in the shared gate; the counter covers native tree lifetimes explicitly.
