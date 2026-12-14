# Theme schema translation

Rank 345 translates `crates/theme_settings/src/schema.rs` at pinned revision
`1ee5d079e0c70319134f3579db345be210b808bb`. All six production functions and three
production comment tokens are retained; the inline test module is excluded from
the source inventory. The generated tables cover all 42 status-color outputs,
144 theme-color outputs, and 147 referenced theme-color input fields.

## Behavior

Syntax overrides retain independently owned key strings and copy scalar style
values. Color refinement preserves every field and fallback: deprecated scrollbar
values, active scrollbar and minimap colors, panel overlays, pane borders, search
highlights, version-control and diff-hunk colors, bracket highlights, Vim and Helix.
Conflict marker aliases select the optional text before parsing; a present invalid
primary value therefore suppresses its legacy fallback. Other chains fall back
after parsing, exactly as in the pinned function.

The six light/dark hunk opacity constants multiply the existing alpha. Minimap
fallbacks cap alpha at 0.7 while explicit overrides retain their alpha. Overlay
colors blend through GPUI's RGB rule before forcing opacity. Color parsing accepts
the four GPUI hexadecimal forms and Rust Unicode whitespace, and retains Rust's
acceptance of a leading plus in a two-character hexadecimal component.

## Ownership and external dependencies

Settings records, maps, theme families, and returned syntax override collections
are explicit owners with independent cloning. Read functions borrow their inputs.
`SyntaxOverrides` wraps the returned collection so moving the result is checked.
No reference escapes an input owner; the retained map keys are copied.

The external GPUI color and palette conversion services have executable f32 color
adapters. Font style is a scalar enum and font weight retains its f32 value. Native
settings/theme records expose the fields consumed by this source. Full settings
serialization, schemars metadata generation, and the rest of ThemeStyleContent are
external configuration-service responsibilities; this module supplies typed value
records, not a replacement for that entire crate.

The repetitive field translation is reproducible with
`python3 scripts/generate_themeschema_tables.py /path/to/pinned/zed`.
The generator verifies the source blob, asserts table sizes, and rejects any
unrecognized expression. Its output preserves branch and fallback order; source
functions and comments are checked by the second-batch audit.

Eight focused behavior groups cover explicit and fallback colors, light/dark alpha,
invalid-versus-missing aliases, overlay blending, Unicode color parsing, and returned
key lifetime. Two negative fixtures reject moved input and output owners. The final
batch receipt records the compiler revision, sanitizer results, and file hashes.

The schema translation follows GPL-3.0-or-later. The adapted GPUI color operations
retain Apache-2.0 attribution and the license in `themeschema/LICENSE-APACHE`.
