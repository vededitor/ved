# DirectWrite text system translation

Rank 162 translates `crates/gpui_windows/src/direct_write.rs`, production
lines 1–1797, at Zed `1ee5d079e0c70319134f3579db345be210b808bb`. All 71
production functions are mapped in the manifest. The 37 original comment
tokens, including safety comments, are retained in `source_comments.v` with
their Rust line numbers. The inline test module beginning at line 1798 is
outside the production scope.

## Local implementation

V implements factory/loader setup and unregister-on-drop, font selection from
custom then system collections, refreshing system fonts before a second
selection attempt, and caches keyed by the complete requested font and native
IUnknown identity. Font feature handling preserves DirectWrite's three
default ligature/context features and explicit disabling. Fallback generation
enumerates requested families, reads their Unicode ranges, adds mappings,
then appends the system fallback mappings. Native font data is added to the
builder and a new custom collection replaces the old collection.

Layout encodes UTF-16, configures every font run, alternates the next larger
f32 size at run boundaries to break ligatures, and implements the original
text-renderer callbacks. The string-index converter keeps UTF-8 byte offsets
and UTF-16 offsets synchronized. Cluster analysis assigns all glyphs in a
cluster to the same source byte index; zero-glyph tab runs retain invisible
space glyphs with hit-test advances. Unexpected native fallback faces are
resolved and cached. U+2028/U+2029 segments keep their separator at the end,
clip the font runs, merge equal-font output runs and accumulate horizontal
offsets on one baseline.

Rasterization chooses rendering/grid-fit/antialias modes, substitutes bitmap
rendering for outline mode, filters COLR layers, unions nonempty native bounds,
and falls back to monochrome when color rasterization fails. V expands
ClearType RGB coverage to four-byte pixels, computes color brightness,
contrast and gamma correction, clips color coverage, composites premultiplied
channels, and converts the result to straight BGRA. Font metrics,
typographic bounds, advances, feature tags, localized names, system font
settings and style/weight conversions also execute locally.

## Native contracts

`Backend.call` accepts a typed `NativeCall` and returns `NativeReply`. Its
`NativeOp` cases correspond to imported DirectWrite, Win32 and GPUI operations.
The adapter supplies actual COM calls and raw data; it does not select/cache
fonts, build final line layouts, decide glyph placement, composite pixels or
perform source-local fallbacks.

`draw_layout` returns the raw glyph-run callback records in native callback
order. Each record retains its font face and carries the original declared
lengths, null-array flags, UTF-16 text position, cluster map, glyph IDs,
advances and offsets. V runs the translated `DrawGlyphRun` logic over those
records. The bridge must preserve the native callback stream and the source's
pixel-snapping properties: enabled snapping, identity transform and one pixel
per DIP. Underline, strikethrough and inline-object callbacks retain the
source's explicit not-implemented errors.

The typed array boundary replaces raw borrowed pointers with owned adapter
buffers whose lifetime covers the callback replay. `slice_from_nullable`
performs the source's null/zero-length check, and also rejects an adapter
buffer shorter than its declared length. All buffers are borrowed while the
local callback processes them. Input V strings at this Rust `str` boundary
must contain valid UTF-8, and font-run lengths must fall on valid byte
boundaries.

Native enum cases are semantic names, mapped by the platform adapter to the
corresponding SDK constants. `font_smoothing.boolean` reports whether the
native value is `FE_FONTSMOOTHINGCLEARTYPE`; retrieval failure retains the
source's default of enabled subpixel rendering. Font style replies preserve
the SDK's raw integer for the source's integer conversion. Font fallback
range-count queries return the populated count even when DirectWrite reports
the expected buffer-too-small status. `no_color` normalizes
`DWRITE_E_NOCOLOR`, allowing the source's empty-layer branch. Other native
errors remain errors.

`NativeHandle.resource` owns one COM retain or another native release context.
`raw`, when nonzero, supplies the native interface handle used by operations;
otherwise the resource ID is used. `identity` is the canonical IUnknown
identity used by the source's face cache. This allows a bridge to keep release
bookkeeping separate from the interface pointer. `NativeResource.release`
must release that ownership unit exactly once. All omitted native operations
return operation-specific dependency errors. Missing nonzero release handlers
fail explicitly.

`resolve_family` is the imported GPUI font-name fallback helper.
`renderer_font_info` supplies the imported DirectX renderer's grayscale
contrast and gamma ratios. Subpixel variant counts are explicit backend
configuration. A real adapter must supply the platform values; zero counts
are invalid.

## Ownership and validation

COM handles use fully qualified `Arc[directwrite.NativeHandle]` owners.
Borrowed callback records and font-array entries are accessed by index to
avoid retaining accidental loop copies. The registration lease implements
`Drop`, unregisters the loader once, then releases its retained factory,
loader and backend. Other fields use normal recursive destruction.

The state is an ordinary owned payload inside an Arc, guarded by a mutex
initialized after allocation at its final address. The private guard has an
explicit lifetime, implements `Owned` and `Drop`, and is explicitly released
on every return/error path. Serializing reads is conservative relative to the
Rust RwLock. There are no owning `shared` fields. Native replies expose owning
handles through borrowed clone accessors; the reply's original owners are
released separately. The adapter must not reenter the same text system while
its state guard is held, matching the native calls made under Rust's lock.

The behavior suite covers index conversion and nullable arrays, gamma/color
compositing, font feature/fallback generation and caches, font refresh and
loading, localized names and metrics, separator layout and ligature breaks,
tab and fallback-face callbacks, monochrome/subpixel/color rendering, and
failed-constructor cleanup. Exact retained-owner counts and native release
counters check font handles and the loader/backend lifecycle. The manifest
records the compiler revision, full production build, runnable behavior and
AddressSanitizer commands, source audit, and validated file hashes.
