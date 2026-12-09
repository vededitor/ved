# File icon translation

Rank 912 retains filename, successive suffix, initial stem, compound extension, hidden filename, final extension and default-icon lookup order. A stem association wins over a suffix association for the same candidate even when its icon cannot be resolved. Named folders, generic folders and chevrons consult the current theme and then the optional registry default; missing names and per-state paths fall through independently. Folder indicator variants preserve the icon default and render-order fields.

The existing icontheme module supplies the actual icon records and default theme. ThemeContext is the typed boundary for GPUI App, GlobalTheme and ThemeRegistry. It owns Arc handles for the active theme and optional registry default; absence of the latter models the original registry error converted to None. Each FileIcons instance clones the theme Arc and every returned SharedString clones the icon-path Arc. No raw-pointer imitation of shared ownership is used. Path helpers reproduce the selected util::paths lookup operations, host separators, and invalid-UTF-8 refusal using owned temporary strings and borrowed lookup inputs.

The current compiler's temporary owning map/option bindings emitted duplicate
cleanup in this module's initial port. Lookups now clone directly from borrowed
map projections and use optional chaining (`?.clone()`), keeping the stored Arc
owner alive. The first filename prefix uses an explicit presence flag plus an
owned string to avoid erroneous cleanup of a mutable optional string on early
return. These representations preserve the Rust lookup order and Arc allocation
identity. Normal and ASAN/UBSAN behavior execution validate the corrected paths.
