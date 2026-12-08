# Theme color definitions and accessors

Pinned source: `crates/theme/src/styles/colors.rs`, rank 426, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The port retains all 144 palette fields, all 112 `ThemeColorField` variants in
source order, every match arm, CodeLens's optional foreground fallback, panel
overlay blending, the borrowed iterator, owned vector collection, and named
application-theme color enumeration. All 182 production comment tokens remain
next to their translated fields. The enum intentionally omits palette fields
that the Rust enum omits.

`ThemeColors` explicitly implements `Owned`, since Rust derives `Clone` but not
`Copy` even though its color components are scalar values. Read accessors borrow
`&ThemeColors`; `ThemeColorIterator['a]` retains an explicit named borrow.
`to_vec` owns a snapshot of scalar entries. Application handles use real
`sync.arc.Arc[ThemeStyles]`; cloning a handle retains its allocation. A borrowed
palette cannot escape its application owner. Syntax and accent colors preserve
Rust's shared ownership; player vectors copy on explicit cloning.

The GPUI application, color conversion and sibling theme types are typed
compatibility boundaries. `App` exposes a supplied theme and does not discover a
live desktop application's global theme. The color adapter implements the pinned
GPUI HSLA/RGBA conversion and blending used by this source; it retains the
destination alpha during RGB interpolation. Theme defaults are supplied by the
caller. `new_theme_styles` creates empty accent/player/syntax collections for
compilable integration and does not claim to load the native theme catalog.

The Refineable dependency is represented by complete field-wise color overrides
and JSON optional hex-color decoding. Missing keys and null do not overwrite a
color, and unknown keys are ignored. Native rendering, global theme installation,
and serialization of the other sibling theme structures remain integration
responsibilities. The source map records the five source-defined production
functions; adapter methods and generated trait equivalents are separate.
