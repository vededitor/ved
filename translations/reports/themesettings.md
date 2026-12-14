# Theme settings integration translation

This module translates rank **719**, `crates/theme_settings/src/theme_settings.rs`,
from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob
`c18212c597fbf07ce81bbfaf9c96221da37ebe1b`). The function/comment map covers all
**20 production functions and 24 comment tokens** across the source's 463 lines.

## Translated behavior

The stateless provider's accessors are module functions. They return the
application's actual UI and buffer fonts through named `'a` borrows, read adjusted
and clamped font sizes, and report UI density.
Initialization installs that provider, loads bundled themes only for `LoadThemes.all`,
selects the configured theme and icon theme, and retains the previous settings for
the detached settings observer. `App.settings_changed()` is the executable event
body. It independently checks all six font settings, compares resolved theme names
and complete override values, invokes the corresponding resets, and refreshes
windows when a theme is reloaded.

Theme lookup first tries the configured name, then the appearance-specific default,
and finally One Dark. Missing configured values are logged only after extensions
have loaded. Icon lookup falls back to `Zed (Default)`. Overrides apply in the
source order: experimental overrides, followed by the selected theme's overrides.
An absent override returns the original shared theme allocation.

Bundled loading filters `themes/` assets to `.json` paths, skips absent assets,
logs I/O and parse failures, and continues with other assets. User loading accepts
JSON comments and trailing commas, warns about `scrollbar_thumb.background`, and
propagates malformed input. The family decoder preserves required-field,
duplicate-known-field, appearance, positional-struct, UTF-8, and JSON lexical
validation. Style validation reuses the existing `themecontent` decoder; the local
typed adapter retains strings directly and keeps all 147 theme color fields and
42 status color fields.

Refinement applies appearance-specific palettes, status-derived background defaults,
player overrides, theme color refinements and their player-derived selection
background, accent overrides, syntax styles, window background appearance, system
colors, random UUIDs, and the existing default color scales. Player overrides keep
existing fields when missing or invalid and append zero-default entries as needed.
Accent overrides replace the shared color list only if at least one color parses.
Scroll adjustment considers the sign of either pixel or line deltas, changes the
temporary buffer size by one pixel, clamps it, and leaves persisted settings intact.

## Ownership

Theme lookup, current global themes, syntax themes, and accent color arrays use
`sync.arc.Arc`. Clones retain the same allocation. Explicit `Drop` implementations
release the nested syntax and accent owners, and tests use `Weak` handles to verify
the final release. A modified theme receives an independent theme value; unchanged
shared style owners remain shared until replaced. There are no unsafe ownership
casts or compiler patches in the module.

The native Rust registry's interior mutation is exposed as an exclusive V `mut`
borrow in this stand-alone registry adapter. Previous settings are independent
immutable snapshots, not replacements for mutable runtime state. The experimental
override uses a checked zero-or-one owned array to represent the Rust `Option`.
Font accessors tie their returned references to the borrowed application's
lifetime. Negative fixtures require rejection of a font reference escaping
its application and reuse of a consumed theme family; an imported positive fixture
checks the corresponding valid borrowed and moved APIs.

## Integration boundaries

`Runtime` is the typed native GPUI boundary for theme-system initialization,
provider installation, detached SettingsStore delivery, global theme installation,
font notifications, and window refresh. A host supplies the existing application
instance and dispatches its settings events to `App.settings_changed()`; it must keep
the detached native subscription alive for the application's lifetime. `Assets`
provides the binary's asset listing and byte loading. `Diagnostics` receives errors
and warnings. `PaletteProvider` supplies the complete native light/dark palette;
the default missing provider reports an error and never invents missing colors.
Existing `themeschema`, `themecontent`, `defaultcolors`, and `icontheme` translations
provide schema behavior, shared settings names, palettes/scales, and icon themes.
Native application and window integration therefore remains an explicit host task.

## Validation

The focused validator is run against the unchanged upstream V compiler with
`-ownership -nocache -cc gcc -gc none -no-skip-unused`, plus AddressSanitizer and
UndefinedBehaviorSanitizer for behavior and positive ownership controls. The test
suite covers merge edge cases, both appearances, JSON validation and warnings,
bundled/user loading, fallback order and logging, Arc identity, override precedence,
all six independent reset observations, dynamic selection, provider borrows,
temporary scrolling changes, and final shared-owner release.

The fresh machine-readable receipt is emitted to
`build/ui_ports/themesettings_validation.json`; it records the actual compiler
revision, immutable source/dependency fingerprints, audit results, test execution,
and the exact ownership diagnostics. No result is inferred from a prior build.
