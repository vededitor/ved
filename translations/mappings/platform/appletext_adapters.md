# Apple text system translation

`appletext` translates all 36 production declarations and 69 comment tokens in
`crates/gpui_apple/src/text_system.rs`, including the direct CoreText collection
function declaration and the lenient descriptor-attribute helpers. Its required
`Backend` interface supplies missing CoreText, CoreGraphics, font-kit and GPUI
operations. The translated policy, caches, iteration, coordinate conversions,
UTF indexing, filtering and bitmap conversion remain local V code.

Native fonts, handles, descriptors, arrays, attributes and shaped lines own real
Arc-backed native leases from `lsplogstore`. A bridge must return an owned native
reference for create-rule operations. Get-rule conversion explicitly clones that
owner; the final release callback disposes the native reference. The text system
owns synchronized state and clears font, source and backend owners when dropped.
Its callbacks borrow pixel staging arrays only for the duration of drawing.
Memory-font bytes move into an `arc.Arc[[]u8]`; the native bridge must retain it
for as long as font-kit can access those bytes. Embedded inputs are explicitly
owned V buffers, preserving lifetime safety without a raw static slice.

Font selection first checks exact font configuration, then the family/features/
fallback key. It tries memory sources before system sources, validates the `m`
glyph with the Segoe Fluent Icons exception, validates native traits and
PostScript names, and deduplicates only within a single family load. A later load
with different features or fallbacks can register the same PostScript names
again. The native matching algorithm is a typed backend operation supplied with
the source's style, weight and default stretch. Names and feature/fallback
configurations are owned typed values; a bridge maps them to its GPUI equivalents.

Rasterization expands bounds by one pixel on each side, reserves an extra pixel
for each nonzero subpixel variant, preserves the source's transforms and
CoreGraphics drawing flags, and selects RGBA or alpha-only storage. macOS
dilation controls smoothing and gray fill. Emoji output swaps red/blue and
removes premultiplied alpha. Allocation checks reject invalid bitmap sizes.
`RasterConfig` exposes every native drawing choice for the bridge and tests.

Line layout converts the provided UTF-8 byte runs to the actual UTF-16 lengths
reported by CoreText's attributed string. It accounts for ignored text such as a
leading BOM. Alternating nonempty runs receive the next representable font size
to prevent cross-run ligatures, while the first run keeps the exact point size.
Shaped runs are merged by adjacent font ID; backward UTF-16 indices restart the
converter, and surrogate pairs advance to valid UTF-8 boundaries. Native widths,
scaled ascent/descent and emoji markers are preserved.

`StringIndexConverter['a]` borrows its input using an explicit lifetime and owns
its cursor state; cloning copies the cursor while retaining the same input
borrow. Font and converter move/escape fixtures check these boundaries.
Font-smoothing preference lookup is cached globally on first use. Only an
explicit numeric zero disables smoothing; other or missing values leave it
enabled. `Backend.hsla_to_rgba` supplies the missing GPUI color conversion before
the locally translated luminance calculation.

The native backend is intentionally required; this module does not pretend to
shape or draw real Apple fonts on a platform without that integration. Tests use
a deterministic backend and validate cache/filter decisions, owner release,
buffer contents and flags, Unicode layout, native attribute ownership and
smoothing policy.

Function-root cleanup guards keep rejected font faces, cached native-font
arguments, Create-rule collections, and descriptor arrays owned until their
last use and then release them on every return. Named borrowed helpers perform
filtering and cache lookup; accepted font faces move out of their guard into the
cache. Regressions verify Weak expiry for every rejected-font branch and the
cached-native-font branch, plus exact native release totals for successful and
missing-descriptor enumeration. These checks caught omitted cleanup in the
current compiler's early-return and nested-lock paths; no compiler changes are
used.

The same guards cover the currently loaded font handle, unprocessed handles on
load failure, attributed strings, shaped native lines, and glyph-run fonts.
Exact release totals verify both family reloads, an early font-load error,
normal shaping with cached and newly cached fonts, and an empty shaped line.
Only newly cached fonts remain live after shaping, as required by the source.
