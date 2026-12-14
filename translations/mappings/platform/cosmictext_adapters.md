# Cosmic text system translation

Rank 195 translates `crates/gpui_wgpu/src/cosmic_text_system.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, production lines 1–1208. All 49
production functions, including both `font-kit` configurations, and all 40
production comment tokens are mapped in the JSON manifest. Original comments
are retained with source lines in `cosmictext/source_comments.v`.

## Implemented logic

The V state owns font-family and loaded-face caches, resolves configured
fallback chains, filters unsuitable primary faces while leaving the native
database intact, preserves shared feature/fallback data across faces, and
selects the requested weight/style. The default selection algorithm executes
locally; `-d font_kit` selects the source's optional native font-kit matcher.
The feature tag conversion, font properties and complete stretch mapping are
also implemented locally.

Layout splits paragraph separators into independent shaping segments, clips
font runs, picks a font for each extended grapheme, coalesces contiguous font
spans, passes explicit attributes to the native shaper, resolves native fallback
fonts, removes the emoji variation-selector crash case, adjusts glyph offsets,
merges adjacent output runs, and reports missing glyphs once per grapheme with
the appropriate monospace/proportional class. The missing-glyph sink receives
owned reports after the source-local sorting, deduplication and classification.

Rasterization computes the Swash scaler and renderer parameters, source order,
hinting and subpixel offsets. It caches nonempty images between bounds and
bitmap requests, consumes that cache, converts RGBA/subpixel data to BGRA, and
expands alpha masks to four channels only when requested. Empty raster bounds
and glyph IDs outside u16 return errors.

## Native adapters

`Host` describes operations imported from cosmic-text/fontdb, Swash,
unicode-segmentation, unicode-bidi, font-kit and GPUI. These adapters must return
the actual native font metrics, character maps, shaped glyphs, raster images,
extended-grapheme byte ranges, and bidi paragraph class. `shape_line` receives
advanced shaping, tab width four, disabled wrapping/ellipsizing/hinting, and the
font size explicitly; V does not substitute approximate shaping. `new_context`
creates the font system, scratch buffer and scale context, and supplies the
actual GPUI subpixel variant constants. The no-system-font constructor passes
`en-US` and an empty font database request. Native font data and font system
resources have independent owning release callbacks.

`MissingHost` returns an operation-specific dependency error for every missing
native operation. Native callback failures remain explicit through Result
return types. A missing `MissingGlyphSink.report` callback panics with its named
dependency. These additional Result boundaries make an absent native backend
reviewable without replacing source-local layout or rendering decisions.

The existing `gpuiplatform.Font` contract lacks the feature values and optional
fallback list required by this source. This module therefore defines complete
typed value contracts at that boundary; an integration adapter converts the
surrounding platform's values without changing the translated logic.

## Ownership

`CosmicTextSystem` owns an Arc containing the ordinary state payload. The
private lifetime guard owns a mutex lock, and every operation explicitly drops
that guard before returning. The mutex is initialized only after allocation at
its final address. Serializing read access as well as writes is conservative
relative to Rust's RwLock and preserves its data and mutation ordering.

Loaded fonts own `Arc[cosmictext.NativeFont]`; fallback chains and missing-glyph
sinks use independently retained Arcs. No owned payload is stored in V
`shared`, and the cell has no custom destructor that would suppress recursive
field cleanup. Every Arc/Weak generic argument is module qualified. Native
release destructors are idempotent. Native adapter and sink callbacks execute
while the state is locked, matching the Rust methods; they must not re-enter
the same text system.

The focused behavior suite covers cache/face selection, exact nested font and
sink Arc release, feature validation, fallback grapheme spans, separator
offsets and run merging, deduplicated missing glyphs, raster cache/swizzling/
mask expansion, emoji/native fallback handling, and both matching branches.
Validation uses unmodified V 0.5.2 revision
`ec332e490be962418b1a9fabb43b1f763f8171a1` with ownership, uncached builds and
warnings as errors. Exact commands and outcomes are recorded in the manifest.
