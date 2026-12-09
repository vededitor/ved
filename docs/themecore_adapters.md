# Theme core (rank 941)

The port retains appearance conversion, all four independent untiled-corner
conditions, default-dark-theme selection with first-entry fallback, system
appearance globals, theme/icon replacement, borrowed style accessors and
appearance-dependent lightness clamping. Negative darkening amounts remain
unbounded above, as in Rust. Theme data and assets move into their owners;
`sync.arc` preserves shared theme, syntax-theme and icon-theme ownership.
Accessors use named apostrophe lifetimes tied to the owning theme or app.
An explicit idempotent destructor releases the original syntax Arc and owned
style/string storage. A strong-count regression checks that destruction does
not merely release a cloned field projection.

`ThemeServices` supplies the sibling registry and font-cache operations. The
registry contains the actual ordered base themes and default icon theme. The
initialization function moves either the supplied assets or an empty source
into that service and never loads bundled JSON or settings on its own. An empty
registry returns an explicit error at the point Rust unwraps; native integration
must satisfy the same nonempty-registry precondition.

`App` is a local typed global-context adapter. Accessing the global before
initialization fails explicitly. Style payload structs retain their supplied
colors and syntax data, while operations belonging to sibling style modules
remain at that boundary. `Decorations` is the typed Styled corner-refinement
boundary. `IconThemeDecoder.from_slice` supplies the missing lenient JSON and
icon-schema decoder; input bytes are borrowed and errors pass through unchanged.
The port does not substitute a permissive parser for that validation contract.
